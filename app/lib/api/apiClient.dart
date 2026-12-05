// ignore_for_file: file_names
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiFailure implements Exception{
  const ApiFailure(this.code,{this.status,this.retryAfter});
  final String code;
  final int? status;
  final int? retryAfter;
}

class ApiClient{
  ApiClient(this.baseUrl,{http.Client? client}):_client=client??http.Client();
  final Uri baseUrl;
  final http.Client _client;

  Future<Map<String,dynamic>> request(String method,String path,{
    Map<String,Object?>? body,String? token,
  }) async{
    final abort=Completer<void>();
    final timer=Timer(const Duration(seconds:20),()=>abort.complete());
    try{
      final request=http.AbortableRequest(method,baseUrl.resolve(path),
        abortTrigger:abort.future,
      )..followRedirects=false;
      request.headers['Accept']='application/json';
      if(token!=null)request.headers['Authorization']='Bearer $token';
      if(body!=null){
        request.headers['Content-Type']='application/json';
        request.body=jsonEncode(body);
      }
      final response=await http.Response.fromStream(await _client.send(request));
      Map<String,dynamic>? data;
      try{
        if(response.body.isNotEmpty)data=jsonDecode(response.body) as Map<String,dynamic>;
      }catch(_){
        // Proxies and unavailable services may return a non-JSON error page.
      }
      if(response.statusCode<200 || response.statusCode>=300){
        final error=data?['error'];
        throw ApiFailure(error is Map && error['code'] is String?
          error['code'] as String:'server_error',status:response.statusCode,
          retryAfter:int.tryParse(response.headers['retry-after']??''),
        );
      }
      if(response.statusCode==204)return {};
      if(data==null)throw const ApiFailure('server_error');
      return data;
    }on ApiFailure{
      rethrow;
    }on http.ClientException{
      throw const ApiFailure('network_error');
    }catch(_){
      throw const ApiFailure('network_error');
    }finally{
      timer.cancel();
    }
  }

  void close()=>_client.close();
}
