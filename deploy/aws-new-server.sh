#!/bin/bash
# Dubyx — create a brand-new server from AWS CloudShell, end to end.
#
#   curl -fsSL https://raw.githubusercontent.com/arjunskumarv2/dubyx/main/deploy/aws-new-server.sh | bash
#
# Creates, in ap-south-1 (Mumbai):
#   - a permanent Elastic IP, so the address never changes on stop/start
#   - a security group open on 80/443 only
#   - an IAM role so the box can be managed from CloudShell via SSM (no SSH key)
#   - an Amazon Linux 2023 instance that installs Docker, Postgres, the API,
#     the admin portal and the staff web app, with HTTPS from Let's Encrypt
#   - the default accounts (superadmin@ / admin@ / sales1@dubyx.sa)
#
# Existing instances are left untouched.
set -euo pipefail

REGION="${REGION:-ap-south-1}"
TYPE="${TYPE:-t3.small}"
NAME="${NAME:-dubyx}"
# CloudShell sets AWS_REGION to its own region, and that beats
# AWS_DEFAULT_REGION — so set both, or everything lands in the wrong region.
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"
echo "==> Region: $REGION"

echo "==> Elastic IP"
# Reuse a spare one from an earlier run rather than paying for two
ALLOC_ID=$(aws ec2 describe-addresses --filters Name=tag:Name,Values=$NAME \
  --query 'Addresses[?AssociationId==null]|[0].AllocationId' --output text)
if [ -z "$ALLOC_ID" ] || [ "$ALLOC_ID" = "None" ]; then
  ALLOC_ID=$(aws ec2 allocate-address --domain vpc \
    --tag-specifications "ResourceType=elastic-ip,Tags=[{Key=Name,Value=$NAME}]" \
    --query AllocationId --output text)
fi
IP=$(aws ec2 describe-addresses --allocation-ids "$ALLOC_ID" --query 'Addresses[0].PublicIp' --output text)
DOMAIN="${IP//./-}.sslip.io"
echo "    $IP  ->  https://$DOMAIN"

echo "==> Security group"
VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SG_ID=$(aws ec2 describe-security-groups --filters Name=group-name,Values=$NAME-web Name=vpc-id,Values=$VPC_ID \
  --query 'SecurityGroups[0].GroupId' --output text 2>/dev/null || true)
if [ -z "$SG_ID" ] || [ "$SG_ID" = "None" ]; then
  SG_ID=$(aws ec2 create-security-group --group-name $NAME-web --description "Dubyx HTTP/HTTPS" \
    --vpc-id "$VPC_ID" --query GroupId --output text)
  aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --ip-permissions \
    'IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0}]' \
    'IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=0.0.0.0/0}]' >/dev/null
fi
echo "    $SG_ID"

echo "==> IAM role for SSM (manage the box from CloudShell, no SSH key)"
# Each piece is checked on its own, so a half-finished earlier run is completed
if ! aws iam get-role --role-name $NAME-ssm >/dev/null 2>&1; then
  aws iam create-role --role-name $NAME-ssm --assume-role-policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
fi
aws iam attach-role-policy --role-name $NAME-ssm \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
if ! aws iam get-instance-profile --instance-profile-name $NAME-ssm >/dev/null 2>&1; then
  aws iam create-instance-profile --instance-profile-name $NAME-ssm >/dev/null
fi
if [ "$(aws iam get-instance-profile --instance-profile-name $NAME-ssm --query 'length(InstanceProfile.Roles)' --output text)" = "0" ]; then
  aws iam add-role-to-instance-profile --instance-profile-name $NAME-ssm --role-name $NAME-ssm
  sleep 15  # a new instance profile takes a moment to become usable
fi

echo "==> Launching $TYPE"
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query Parameter.Value --output text)
USERDATA=$(cat <<EOF
#!/bin/bash
exec > /var/log/dubyx-setup.log 2>&1
curl -fsSL https://raw.githubusercontent.com/arjunskumarv2/dubyx/main/deploy/bootstrap.sh -o /root/bootstrap.sh
DOMAIN=$DOMAIN bash /root/bootstrap.sh
cd /opt/dubyx/deploy && docker compose exec -T api node seed-dist/seed.js
echo DUBYX_SETUP_DONE
EOF
)
INSTANCE_ID=$(aws ec2 run-instances --image-id "$AMI" --instance-type "$TYPE" \
  --security-group-ids "$SG_ID" --iam-instance-profile Name=$NAME-ssm \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20,VolumeType=gp3}' \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" \
  --user-data "$USERDATA" --query 'Instances[0].InstanceId' --output text)
echo "    $INSTANCE_ID"
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
aws ec2 associate-address --instance-id "$INSTANCE_ID" --allocation-id "$ALLOC_ID" >/dev/null

echo "==> Installing (about 10 minutes)"
for i in $(seq 1 90); do
  if curl -fsS -m 5 "https://$DOMAIN/health" >/dev/null 2>&1; then OK=1; break; fi
  printf '.'; sleep 10
done
echo

cat <<DONE

=========================================================
 Elastic IP   $IP           <- send this to Claude
 Portal       https://$DOMAIN
 Staff app    https://$DOMAIN/app/
 API          https://$DOMAIN/api
 Instance     $INSTANCE_ID
 Login        admin@dubyx.sa / DubYx@2024!  (change it)
=========================================================
DONE
[ "${OK:-}" = 1 ] || echo "Not answering yet — give it a few more minutes, then open https://$DOMAIN/health"
