// ignore_for_file: file_names
import 'package:flutter/foundation.dart';
import '../api/apiClient.dart';
import 'authModels.dart';
import 'sessionStore.dart';

enum SessionState{restoring,ready,failed}

class AuthSession extends ChangeNotifier{
  AuthSession(this.api,this.store);
  final ApiClient api;
  final SessionStore store;
  SessionState state=SessionState.restoring;
  Account? account;
  VerificationChallenge? challenge;
  ApiFailure? restoreError;
  String? _token;
  bool _disposed=false;

  void _changed(){if(!_disposed)notifyListeners();}

  Future<void> restore() async{
    state=SessionState.restoring;
    restoreError=null;
    _changed();
    try{
      _token=await _readToken();
      if(_token!=null){
        try{
          final data=await api.request('GET','v1/me',token:_token);
          account=_account(data);
        }on ApiFailure catch(error){
          if(error.status!=401)rethrow;
          await _clearToken();
          _token=null;
          account=null;
        }
      }
      state=SessionState.ready;
    }on ApiFailure catch(error){
      restoreError=error;
      state=SessionState.failed;
    }
    _changed();
  }

  Future<void> login(String email,String password) async{
    final data=await api.request('POST','v1/auth/login',body:{
      'email':email.trim(),'password':password,
      'client_name':'clubCast ${defaultTargetPlatform.name}','session_mode':'bearer',
    });
    await _acceptSession(data);
  }

  Future<void> register(String name,String email,String password) async{
    final data=await api.request('POST','v1/auth/register',body:{
      'display_name':name.trim(),'email':email.trim(),'password':password,
    });
    challenge=_challenge(data,email.trim());
    _changed();
  }

  Future<void> requestVerification() async{
    final data=await _authorized('POST','v1/auth/verification/request');
    challenge=_challenge(data,account!.email);
    _changed();
  }

  Future<void> confirm(String code) async{
    final pending=challenge;
    if(pending==null)throw const ApiFailure('verification_expired');
    final data=await api.request('POST','v1/auth/verification/confirm',body:{
      'verification_id':pending.id,'code':code,
      'client_name':'clubCast ${defaultTargetPlatform.name}','session_mode':'bearer',
    });
    await _acceptSession(data);
  }

  Future<void> resend() async{
    final pending=challenge;
    if(pending==null)throw const ApiFailure('verification_expired');
    try{
      await api.request('POST','v1/auth/verification/resend',body:{
        'verification_id':pending.id,
      });
      pending.resendAt=DateTime.now().add(const Duration(seconds:60));
    }on ApiFailure catch(error){
      if(error.retryAfter!=null){
        pending.resendAt=DateTime.now().add(Duration(seconds:error.retryAfter!));
      }
      rethrow;
    }
    _changed();
  }

  void abandonVerification(){
    challenge=null;
    _changed();
  }

  Future<void> logout() async{
    await api.request('POST','v1/auth/logout',token:_token);
    await _clearToken();
    _token=null;
    account=null;
    challenge=null;
    _changed();
  }

  Future<Map<String,dynamic>> _authorized(String method,String path) async{
    try{
      return await api.request(method,path,token:_token);
    }on ApiFailure catch(error){
      if(error.status==401){
        await _clearToken();
        _token=null;
        account=null;
        challenge=null;
        _changed();
      }
      rethrow;
    }
  }

  Future<void> _acceptSession(Map<String,dynamic> data) async{
    final Account next;
    final String token;
    try{
      next=_account(data);
      token=data['token'] as String;
      if(token.isEmpty)throw const FormatException();
    }catch(_){
      throw const ApiFailure('server_error');
    }
    try{
      await store.write(token);
    }catch(_){
      // Do not leave a newly issued, unremembered session active on the server.
      try{await api.request('POST','v1/auth/logout',token:token);}catch(_){}
      throw const ApiFailure('session_storage');
    }
    _token=token;
    account=next;
    challenge=null;
    state=SessionState.ready;
    _changed();
  }

  Account _account(Map<String,dynamic> data){
    try{return Account.fromJson(data['user'] as Map<String,dynamic>);}
    catch(_){throw const ApiFailure('server_error');}
  }

  VerificationChallenge _challenge(Map<String,dynamic> data,String email){
    try{return VerificationChallenge.fromJson(
      data['verification'] as Map<String,dynamic>,email,
    );}catch(_){throw const ApiFailure('server_error');}
  }

  Future<String?> _readToken() async{
    try{return await store.read();}
    catch(_){throw const ApiFailure('session_storage');}
  }

  Future<void> _clearToken() async{
    try{await store.clear();}
    catch(_){throw const ApiFailure('session_storage');}
  }

  @override
  void dispose(){
    _disposed=true;
    api.close();
    super.dispose();
  }
}
