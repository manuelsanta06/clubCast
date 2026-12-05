// ignore_for_file: file_names
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionStore{
  SessionStore(Uri server,{FlutterSecureStorage? storage}):
    _key='clubcast.session.${base64Url.encode(utf8.encode(server.toString()))}',
    _storage=storage??const FlutterSecureStorage(
      iOptions:IOSOptions(accessibility:KeychainAccessibility.unlocked_this_device),
    );
  final String _key;
  final FlutterSecureStorage _storage;

  Future<String?> read()=>_storage.read(key:_key);
  Future<void> write(String token)=>_storage.write(key:_key,value:token);
  Future<void> clear()=>_storage.delete(key:_key);
}
