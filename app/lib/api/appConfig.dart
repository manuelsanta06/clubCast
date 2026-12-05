// ignore_for_file: file_names
import 'package:flutter/foundation.dart';

class AppConfig{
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
