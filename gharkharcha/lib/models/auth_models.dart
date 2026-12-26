class Address {
  final String city;
  final String state;
  final String country;

  const Address({
    required this.city,
    required this.state,
    this.country = 'Nepal',
  });

  factory Address.fromJson(Map<String, dynamic> json) => Address(
        city: json['city'] as String? ?? '',
        state: json['state'] as String? ?? '',
        country: json['country'] as String? ?? 'Nepal',
      );

  Map<String, dynamic> toJson() => {
        'city': city,
        'state': state,
        'country': country,
      };
}

class RegisterRequest {
  final String name;
  final String email;
  final String password;
  final Address? address;

  const RegisterRequest({
    required this.name,
    required this.email,
    required this.password,
    this.address,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'password': password,
        'address': (address ?? const Address(city: '', state: '')).toJson(),
      };
}

class LoginRequest {
  final String email;
  final String password;

  const LoginRequest({required this.email, required this.password});

  Map<String, dynamic> toJson() => {'email': email, 'password': password};
}

class AuthTokens {
  final String accessToken;
  final String refreshToken;
  final String tokenType;

  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'bearer',
  });

  factory AuthTokens.fromJson(Map<String, dynamic> json) => AuthTokens(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String? ?? '',
        tokenType: json['token_type'] as String? ?? 'bearer',
      );
}

class UserProfile {
  final String guid;
  final String name;
  final String email;
  final Address? address;

  const UserProfile({
    required this.guid,
    required this.name,
    required this.email,
    this.address,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        guid: json['guid'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        address: json['address'] == null
            ? null
            : Address.fromJson(json['address'] as Map<String, dynamic>),
      );
}
