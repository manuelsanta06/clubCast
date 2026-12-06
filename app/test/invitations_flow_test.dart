import 'dart:convert';
import 'package:app/api/apiClient.dart';
import 'package:app/auth/authSession.dart';
import 'package:app/auth/sessionStore.dart';
import 'package:app/clubs/invitationLinks.dart';
import 'package:app/pages/auth/authGate.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/theme/appTheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final server=Uri.parse('https://api.example.test/');
final inviteOrigin=Uri.parse('https://join.example.test');
final secret=List.filled(43,'A').join();
final link='$inviteOrigin/invite/$secret';
final account={'id':'parent','email':'parent@example.test','display_name':'Alex',
  'email_verified':true,'auth_method':'password','is_superadmin':false};
final club={'id':'club','name':'Club SAGAB','is_active':true,
  'membership':{'is_admin':false,'can_broadcast':true}};
http.Response response(Object value,[int status=200])=>http.Response(jsonEncode(value),status);

Future<void> mount(WidgetTester tester,AuthSession session,InvitationLinks links) async{
  tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme:AppTheme.dark,
    localizationsDelegates:AppLocalizations.localizationsDelegates,
    supportedLocales:AppLocalizations.supportedLocales,home:AuthGate(session:session,invitations:links)));
  await tester.pumpAndSettle();
}

void main(){
  setUp(()=>FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('HTTPS invitation survives authentication and accepts only after explicit consent',(tester) async{
    var accepted=false;
    final api=ApiClient(server,client:MockClient((request) async{
      if(request.url.path=='/v1/auth/login')return response({'user':account,'token':'session'});
      expect(request.headers['Authorization'],'Bearer session');
      if(request.url.path=='/v1/invitations/preview'){
        expect(request.method,'POST');expect(jsonDecode(request.body),{'token':secret});
        return response({'invitation':{'club_id':'club','club_name':'Club SAGAB',
          'expires_at':DateTime.now().add(const Duration(hours:10)).toUtc().toIso8601String()}});
      }
      if(request.url.path=='/v1/invitations/accept'){
        expect(jsonDecode(request.body),{'token':secret});accepted=true;
        return response({'club':club});
      }
      if(request.url.path=='/v1/clubs')return response({'clubs':accepted?[club]:[],'next_cursor':''});
      return response({'club':club});
    }));
    final session=AuthSession(api,SessionStore(server));await session.restore();
    final initial=InvitationLinks(server,inviteOrigin)..receive(link);
    await initial.persist();initial.dispose();
    final links=InvitationLinks(server,inviteOrigin);await links.restore();
    expect(()=>links.parse('https://other.example.test/invite/$secret'),throwsA(isA<ApiFailure>()));
    await mount(tester,session,links);
    expect(find.text('Tenés una invitación pendiente. Completá el acceso para aceptarla.'),findsOneWidget);
    await session.login('parent@example.test','password');await tester.pumpAndSettle();
    expect(accepted,isFalse);expect(find.text('Vas a incorporarte con esta cuenta:'),findsOneWidget);
    await tester.ensureVisible(find.text('Aceptar invitación'));
    await tester.tap(find.text('Aceptar invitación'));await tester.pumpAndSettle();
    expect(accepted,isTrue);expect(links.token,isNull);
    expect(find.byTooltip('Cambiar de club'),findsOneWidget);
    expect(find.text('Transmisor'),findsOneWidget);
    await links.persist();expect(await links.storage.read(key:links.key),isNull);
    await tester.pumpWidget(const SizedBox.shrink());links.dispose();session.dispose();
  });

  testWidgets('Back discards a pending invitation, while a rejected session preserves it for login',(tester) async{
    var expired=false;
    final api=ApiClient(server,client:MockClient((request) async{
      if(request.url.path=='/v1/me')return response({'user':account});
      if(expired)return response({'error':{'code':'unauthorized'}},401);
      if(request.url.path=='/v1/auth/logout')return response({'error':{'code':'server_error'}},503);
      if(request.url.path=='/v1/clubs')return response({'clubs':[],'next_cursor':''});
      return response({'invitation':{'club_id':'club','club_name':'Club SAGAB',
        'expires_at':DateTime.now().add(const Duration(hours:10)).toUtc().toIso8601String()}});
    }));
    final store=SessionStore(server);await store.write('session');
    final session=AuthSession(api,store);await session.restore();
    final links=InvitationLinks(server,inviteOrigin)..receive(link);
    await mount(tester,session,links);
    await tester.binding.handlePopRoute();await tester.pumpAndSettle();
    expect(links.token,isNull);expect(find.text('Mis clubes'),findsOneWidget);
    await tester.tap(find.byTooltip('Pegar invitación'));await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),link);
    await tester.tap(find.text('Continuar'));await tester.pumpAndSettle();
    await tester.tap(find.text('Usar otra cuenta'));await tester.pumpAndSettle();
    expect(find.text('Aceptar invitación'),findsOneWidget);expect(links.token,secret);
    expect(session.account,isNotNull);
    await tester.binding.handlePopRoute();await tester.pumpAndSettle();
    expect(find.text('Mis clubes'),findsOneWidget);
    await tester.tap(find.byTooltip('Pegar invitación'));await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),link);
    await tester.tap(find.text('Continuar'));await tester.pumpAndSettle();expired=true;
    await tester.tap(find.text('Aceptar invitación'));await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'),findsOneWidget);expect(links.token,secret);
    await links.persist();
    final restored=InvitationLinks(server,inviteOrigin);await restored.restore();
    expect(restored.token,secret);restored.dispose();
    await tester.pumpWidget(const SizedBox.shrink());await links.persist();links.dispose();session.dispose();
  });
}
