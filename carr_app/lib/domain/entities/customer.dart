class Customer {
  final String id;
  final String name;
  final String email;
  final String? phone;
  final int totalRides;
  final double totalSpent;
  final double walletBalance;
  final double rating;
  final String? profilePictureUrl;

  Customer({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.totalRides = 0,
    this.totalSpent = 0.0,
    this.walletBalance = 0.0,
    this.rating = 5.0,
    this.profilePictureUrl,
  });

  factory Customer.fromJson(Map<String, dynamic> json) => Customer(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        phone: json['phone']?.toString(),
        totalRides: (json['total_rides'] as num?)?.toInt() ?? 0,
        totalSpent: (json['total_spent'] as num?)?.toDouble() ?? 0.0,
        walletBalance: (json['wallet_balance'] as num?)?.toDouble() ?? 0.0,
        rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
    profilePictureUrl: json['profile_picture_url']?.toString(),
  );
}
