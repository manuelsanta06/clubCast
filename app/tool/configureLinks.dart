// ignore_for_file: file_names
// Generates local Xcode settings from the same public defines used by Flutter.
import 'dart:convert';
import 'dart:io';

void main(List<String> args){
  if(args.length!=1){stderr.writeln('Usage: dart run tool/configureLinks.dart .env.development');exitCode=1;return;}
  try{
    final text=File(args.single).readAsStringSync();
    final Map<String,dynamic> values;
    if(text.trimLeft().startsWith('{')){values=jsonDecode(text) as Map<String,dynamic>;}
    else{
      values={};
      for(var line in const LineSplitter().convert(text)){
        line=line.trim();
        if(line.isEmpty || line.startsWith('#'))continue;
        final index=line.indexOf('=');
        if(index<1)continue;
        var value=line.substring(index+1).trim();
        if(value.length>=2 && ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'")))){value=value.substring(1,value.length-1);}
        values[line.substring(0,index).trim()]=value;
      }
    }
    final uri=Uri.parse(values['INVITATION_BASE_URL'] as String? ?? '');
    if(uri.scheme!='https' || !RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(uri.host) ||
      uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path!='/')){throw const FormatException();}
    File('ios/Flutter/Invitation.xcconfig').writeAsStringSync(
      '// Generated locally by tool/configureLinks.dart.\nINVITATION_HOST = ${uri.host}\n');
    stdout.writeln('Updated local iOS invitation host configuration.');
  }catch(_){stderr.writeln('Cannot configure links: check the file and its HTTPS INVITATION_BASE_URL.');exitCode=1;}
}
