import 'dart:convert';
import 'package:app/api/apiClient.dart';
import 'package:app/auth/authSession.dart';
import 'package:app/auth/sessionStore.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/pages/auth/authGate.dart';
import 'package:app/theme/appTheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final server=Uri.parse('https://api.clubcast.example/');
const user={'id':'account-id','email':'parent@example.com',
  'display_name':'Alex','email_verified':true};
http.Response jsonResponse(Object body,[int status=200])=>http.Response(jsonEncode(body),status);

Future<void> showGate(WidgetTester tester,AuthSession session) async{
  await tester.pumpWidget(MaterialApp(theme:AppTheme.dark,
    localizationsDelegates:AppLocalizations.localizationsDelegates,
    supportedLocales:AppLocalizations.supportedLocales,home:AuthGate(session:session)));
  await tester.pumpAndSettle();
}

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>FlutterSecureStorage.setMockInitialValues({}));

  test('Restoration preserves credentials on network failure and clears a rejected session',() async{
    final store=SessionStore(server);
    await store.write('saved-token');
    var offline=true;
    final session=AuthSession(ApiClient(server,client:MockClient((request) async{
      expect(request.headers['Authorization'],'Bearer saved-token');
      if(offline)throw http.ClientException('offline');
      return jsonResponse({'error':{'code':'unauthorized'}},401);
    })),store);
    addTearDown(session.dispose);
    await session.restore();
    expect(session.state,SessionState.failed);
    expect(await store.read(),'saved-token');
    offline=false;
    await session.restore();
    expect(session.state,SessionState.ready);
    expect(session.account,isNull);
    expect(await store.read(),isNull);
  });

  testWidgets('Registration verifies a leading-zero code, persists the session and logs out',(tester) async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store=SessionStore(server);
    final session=AuthSession(ApiClient(server,client:MockClient((request) async{
      expect(request.followRedirects,isFalse);
      switch(request.url.path){
        case '/v1/auth/register':
          expect(jsonDecode(request.body)['display_name'],'Alex');
          return jsonResponse({'verification':{'id':'challenge','expires_in':600,'resend_after':60}},202);
        case '/v1/auth/verification/confirm':
          expect(jsonDecode(request.body)['code'],'001234');
          return jsonResponse({'user':user,'token':'new-token'});
        case '/v1/clubs':
          expect(request.headers['Authorization'],'Bearer new-token');
          return jsonResponse({'clubs':[],'next_cursor':''});
        case '/v1/auth/logout':
          expect(request.headers['Authorization'],'Bearer new-token');
          return http.Response('',204);
        default:throw StateError('Unexpected endpoint');
      }
    })),store);
    await session.restore();
    await showGate(tester,session);
    await tester.ensureVisible(find.text('Crear cuenta'));
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    final fields=find.byType(TextFormField);
    await tester.enterText(fields.at(0),'Alex');
    await tester.enterText(fields.at(1),'parent@example.com');
    await tester.enterText(fields.at(2),'a long memorable password');
    await tester.ensureVisible(find.widgetWithText(FilledButton,'Crear cuenta'));
    await tester.tap(find.widgetWithText(FilledButton,'Crear cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Reenviar en 60 s'),findsOneWidget);
    await tester.enterText(find.byType(TextFormField),'001234');
    await tester.ensureVisible(find.widgetWithText(FilledButton,'Verificar correo'));
    await tester.tap(find.widgetWithText(FilledButton,'Verificar correo'));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no tenés\nclubes asociados'),findsOneWidget);
    expect(await store.read(),'new-token');
    expect(find.byType(TextFormField),findsNothing);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(await store.read(),isNull);
    expect(find.text('Iniciar sesión'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });

  testWidgets('A restored unverified account stays outside the clubs screen',(tester) async{
    final store=SessionStore(server);
    await store.write('pending-token');
    final session=AuthSession(ApiClient(server,client:MockClient((request) async=>
      jsonResponse({'user':{...user,'email_verified':false}}))),store);
    await session.restore();
    await showGate(tester,session);
    expect(find.text('Verificá tu correo'),findsOneWidget);
    expect(find.text('Enviar código'),findsOneWidget);
    expect(find.text('Todavía no tenés\nclubes asociados'),findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });
}
