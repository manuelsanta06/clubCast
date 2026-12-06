// ignore_for_file: file_names
import 'package:flutter/foundation.dart';

class AppConfig{
  static Uri get invitationUrl=>parseInvitationUrl(const String.fromEnvironment(
    'INVITATION_BASE_URL',defaultValue:'https://invitations.invalid',
  ));

  static Uri parseInvitationUrl(String value){
    final uri=Uri.tryParse(value.trim());
    if(uri==null || uri.scheme!='https' || uri.host.isEmpty || uri.userInfo.isNotEmpty ||
      uri.hasQuery || uri.hasFragment || (uri.path.isNotEmpty && uri.path!='/')){
      throw const FormatException('Invalid INVITATION_BASE_URL');
    }
    return uri.replace(path:'');
  }

  static Uri get apiUrl=>parseApiUrl(const String.fromEnvironment(
    'API_BASE_URL',defaultValue:kReleaseMode?'':'http://127.0.0.1:8080',
  ));

  static Uri parseApiUrl(String value,{bool release=kReleaseMode}){
    final uri=Uri.tryParse(value.trim());
    if(uri==null || uri.host.isEmpty || uri.userInfo.isNotEmpty ||
      uri.hasQuery || uri.hasFragment ||
      (uri.scheme!='https' && (release || uri.scheme!='http'))){
      throw const FormatException('Invalid API_BASE_URL');
    }
    return uri.replace(path:uri.path.endsWith('/')?uri.path:'${uri.path}/');
  }
}
