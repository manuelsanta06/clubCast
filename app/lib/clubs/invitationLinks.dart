// ignore_for_file: file_names
import 'dart:async';
import 'dart:convert';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/apiClient.dart';

class InvitationLinks extends ChangeNotifier{
  InvitationLinks(Uri server,this.baseUrl,{FlutterSecureStorage? storage}):
    key='clubcast.invitation.${base64Url.encode(utf8.encode(server.toString()))}',
    storage=storage??const FlutterSecureStorage(
      iOptions:IOSOptions(accessibility:KeychainAccessibility.unlocked_this_device));
  final Uri baseUrl;
  final String key;
  final FlutterSecureStorage storage;
  String? token;
  String? joinedClub;
  bool storageFailed=false;
  bool ready=false;
  bool disposed=false;
  int generation=0;
  StreamSubscription<Uri>? subscription;
  Future<void> writes=Future.value();

  String parse(String value){
    final uri=Uri.tryParse(value.trim());
    if(uri==null || uri.scheme!='https' || uri.host!=baseUrl.host || uri.port!=baseUrl.port ||
      uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
      uri.pathSegments.length!=2 || uri.pathSegments.first!='invite' ||
      !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(uri.pathSegments.last)){
      throw const ApiFailure('invalid_invitation_link');
    }
    return uri.pathSegments.last;
  }

  Future<void> start() async{
    // Subscribe early: app_links includes the cold-start URL in this stream.
    try{
      subscription=AppLinks().uriLinkStream.listen((uri){
        try{receive(uri.toString());}on ApiFailure{/* Ignore unrelated URLs. */}
      },onError:(_){/* Manual paste remains available. */});
    }catch(_){/* Manual paste remains available on unsupported platforms. */}
    await restore();
  }

  Future<void> restore() async{
    final ticket=generation;
    try{
      final saved=await storage.read(key:key);
      if(!disposed && generation==ticket && saved!=null)token=parse(saved);
    }catch(_){storageFailed=true;}
    if(!disposed){ready=true;notifyListeners();}
  }

  void receive(String value){
    final next=parse(value);
    if(disposed || token==next)return;
    generation++;
    token=next;
    notifyListeners();
    persist();
  }

  Future<void> persist(){
    final pending=token;
    writes=writes.then((_) async{
      try{
        if(pending==null){await storage.delete(key:key);}
        else{await storage.write(key:key,value:baseUrl.resolve('/invite/$pending').toString());}
        storageFailed=false;
      }catch(_){storageFailed=true;}
      if(!disposed)notifyListeners();
    });
    return writes;
  }

  void clear(String current,{String? clubID}){
    if(disposed || token!=current)return;
    generation++;
    token=null;
    joinedClub=clubID;
    notifyListeners();
    persist();
  }

  @override
  void dispose(){disposed=true;subscription?.cancel();super.dispose();}
}
