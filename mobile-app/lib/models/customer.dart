class Customer {
  final String id;
  final String shopName;
  final String? arabicShopName;
  final String ownerName;
  final String phone;
  final String? email;
  final String address;
  final String area;
  final String? route;
  final double? latitude;
  final double? longitude;
  final double creditLimit;
  final String? taxNumber;
  final String? vatNumber;
  final String? crNumber;
  final bool isActive;

  /// PENDING until a supervisor approves a customer a salesman added;
  /// orders can only be taken for APPROVED customers.
  final String approvalStatus;
  final String? rejectionReason;

  Customer({
    required this.id, required this.shopName, this.arabicShopName,
    required this.ownerName, required this.phone, this.email,
    required this.address, required this.area, this.route,
    this.latitude, this.longitude, required this.creditLimit,
    this.taxNumber, this.vatNumber, this.crNumber, required this.isActive,
    this.approvalStatus = 'APPROVED', this.rejectionReason,
  });

  bool get isApproved => approvalStatus == 'APPROVED';
  bool get isPending => approvalStatus == 'PENDING';
  bool get isRejected => approvalStatus == 'REJECTED';

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
    id: j['id'], shopName: j['shopName'],
    arabicShopName: j['arabicShopName'],
    ownerName: j['ownerName'], phone: j['phone'], email: j['email'],
    address: j['address'], area: j['area'], route: j['route'],
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
    creditLimit: (j['creditLimit'] as num?)?.toDouble() ?? 0,
    taxNumber: j['taxNumber'], vatNumber: j['vatNumber'], crNumber: j['crNumber'],
    isActive: j['isActive'] ?? true,
    approvalStatus: j['approvalStatus'] ?? 'APPROVED',
    rejectionReason: j['rejectionReason'],
  );
}
