// ignore_for_file: file_names
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ClubPreferences{
  ClubPreferences(Uri server,String userID):
    key='clubcast.lastClub.${base64Url.encode(utf8.encode('$server|$userID'))}';
  final String key;
  late final store=SharedPreferencesAsync();
  Future<String?> read() async{
    try{return await store.getString(key);}
    catch(_){return null;}
  }
  Future<bool> save(String? id) async{
    try{
      if(id==null){await store.remove(key);}else{await store.setString(key,id);}
      return true;
    }catch(_){return false;}
  }
}
