#!/bin/bash
# Dubyx — one-time AWS setup so GitHub Actions can deploy. Run in AWS CloudShell:
#
#   curl -fsSL https://raw.githubusercontent.com/arjunskumarv2/dubyx/main/deploy/aws-github-cicd.sh | bash
#
# GitHub signs in with OpenID Connect (short-lived tokens, no AWS keys stored in
# GitHub). The role it gets can do one thing only: run commands through SSM on
# the Dubyx instance, and only for pushes to main of this repository.
set -euo pipefail

REGION="${REGION:-ap-south-1}"
REPO="${REPO:-arjunskumarv2/dubyx}"
ROLE="${ROLE:-dubyx-github-deploy}"
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
INSTANCE_ID=$(aws ec2 describe-instances \
  --filters Name=tag:Name,Values=dubyx Name=instance-state-name,Values=running \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)
[ "$INSTANCE_ID" = "None" ] && { echo "No running instance tagged Name=dubyx in $REGION"; exit 1; }
echo "==> Account $ACCOUNT, instance $INSTANCE_ID"

PROVIDER="arn:aws:iam::$ACCOUNT:oidc-provider/token.actions.githubusercontent.com"
if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER" >/dev/null 2>&1; then
  echo "==> Adding GitHub as an identity provider"
  aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com \
    --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
fi

TRUST=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "$PROVIDER" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "repo:$REPO:ref:refs/heads/main"
      }
    }
  }]
}
EOF
)
if aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE" --policy-document "$TRUST"
else
  echo "==> Creating role $ROLE"
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "$TRUST" \
    --description "GitHub Actions deploys Dubyx via SSM" >/dev/null
fi

POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "ssm:SendCommand",
      "Resource": [
        "arn:aws:ec2:$REGION:$ACCOUNT:instance/$INSTANCE_ID",
        "arn:aws:ssm:$REGION::document/AWS-RunShellScript"
      ]
    },
    {
      "Effect": "Allow",
      "Action": ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations"],
      "Resource": "*"
    }
  ]
}
EOF
)
aws iam put-role-policy --role-name "$ROLE" --policy-name deploy-via-ssm --policy-document "$POLICY"

# The instance must be registered with SSM (the dubyx-ssm role from aws-new-server.sh)
PING=$(aws ssm describe-instance-information --filters Key=InstanceIds,Values=$INSTANCE_ID \
  --query 'InstanceInformationList[0].PingStatus' --output text)

cat <<DONE

=========================================================
 Send these two lines to Claude:

 AWS_ROLE_ARN=arn:aws:iam::$ACCOUNT:role/$ROLE
 DEPLOY_INSTANCE_ID=$INSTANCE_ID

 SSM agent on the instance: $PING   (must say Online)
=========================================================
DONE
