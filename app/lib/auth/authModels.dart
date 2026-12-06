// ignore_for_file: file_names
class Account{
  const Account({required this.id,required this.email,
    required this.displayName,required this.emailVerified,this.isSuperadmin=false,this.authMethod='password'});
  final String id;
  final String email;
  final String displayName;
  final bool emailVerified;
  final bool isSuperadmin;
  final String authMethod;

  factory Account.fromJson(Map<String,dynamic> json)=>Account(
    id:json['id'] as String,email:json['email'] as String,
    displayName:json['display_name'] as String,
    emailVerified:json['email_verified'] as bool,
    isSuperadmin:json['is_superadmin'] as bool? ??false,
    authMethod:json['auth_method'] as String? ??'password',
  );
}

class VerificationChallenge{
  VerificationChallenge({required this.id,required this.email,
    required this.expiresAt,required this.resendAt});
  final String id;
  final String email;
  final DateTime expiresAt;
  DateTime resendAt;

  factory VerificationChallenge.fromJson(Map<String,dynamic> json,String email){
    final now=DateTime.now();
    return VerificationChallenge(id:json['id'] as String,email:email,
      expiresAt:now.add(Duration(seconds:json['expires_in'] as int)),
      resendAt:now.add(Duration(seconds:json['resend_after'] as int)),
    );
  }
}
