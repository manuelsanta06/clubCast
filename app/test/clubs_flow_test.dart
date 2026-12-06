import 'dart:convert';
import 'package:app/api/apiClient.dart';
import 'package:app/auth/authSession.dart';
import 'package:app/auth/sessionStore.dart';
import 'package:app/clubs/clubPreferences.dart';
import 'package:app/pages/auth/authGate.dart';
import 'package:app/pages/clubs/clubWorkspace.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/theme/appTheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final server=Uri.parse('https://api.example.test/');
Map<String,Object?> club(String id,{bool admin=false,bool broadcast=true,bool member=true})=>{
  'id':id,'name':'Club $id','is_active':true,
  'membership':member?{'is_admin':admin,'can_broadcast':broadcast}:null,
};
http.Response response(Object value,[int status=200])=>http.Response(jsonEncode(value),status);
Map<String,Object?> batch(List<Object?> items)=>{'clubs':items,'next_cursor':''};

class MemoryClubPreferences extends ClubPreferences{
  MemoryClubPreferences():super(server,'viewer');
  String? saved;
  @override
  Future<String?> read() async=>saved;
  @override
  Future<bool> save(String? id) async{saved=id;return true;}
}

Future<AuthSession> makeSession(Future<http.Response> Function(http.Request) handle,{bool global=false}) async{
  final store=SessionStore(server);
  await store.write('session-token');
  final session=AuthSession(ApiClient(server,client:MockClient((request) async{
    expect(request.headers['Authorization'],'Bearer session-token');
    if(request.url.path=='/v1/me'){return response({'user':{
      'id':'viewer','email':'viewer@example.test','display_name':'Alex',
      'email_verified':true,'is_superadmin':global,'auth_method':'password',
    }});}
    return handle(request);
  })),store);
  await session.restore();
  return session;
}

Future<void> mount(WidgetTester tester,AuthSession session,{MemoryClubPreferences? preferences,bool authGate=false}) async{
  tester.view.physicalSize=const Size(390,844);
  tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme:AppTheme.dark,
    localizationsDelegates:AppLocalizations.localizationsDelegates,
    supportedLocales:AppLocalizations.supportedLocales,
    home:authGate?AuthGate(session:session):ClubWorkspace(
      session:session,account:session.account!,preferences:preferences),
  ));
  await tester.pumpAndSettle();
}

void main(){
  setUp(()=>FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Shared club actions follow fresh memberships when refreshing and switching clubs',(tester) async{
    var isAdmin=true;
    var singleClub=false;
    final preferences=MemoryClubPreferences();
    final session=await makeSession((request) async{
      if(request.url.path=='/v1/clubs')return response(batch([club('A',admin:isAdmin),if(!singleClub)club('B')]));
      return response({'club':club(request.url.path.endsWith('/A')?'A':'B',
        admin:request.url.path.endsWith('/A') && isAdmin)});
    });
    await mount(tester,session,preferences:preferences);
    await tester.tap(find.text('Club A'));
    await tester.pumpAndSettle();
    expect(find.text('Administrador y transmisor'),findsOneWidget);
    expect(find.text('Integrantes'),findsOneWidget);
    expect(preferences.saved,'A');
    isAdmin=false;
    await tester.tap(find.byTooltip('Actualizar'));
    await tester.pumpAndSettle();
    expect(find.text('Integrantes'),findsNothing);
    await tester.tap(find.byTooltip('Cambiar de club'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Club B'));
    await tester.pumpAndSettle();
    expect(find.text('Transmisor'),findsOneWidget);
    expect(find.text('Administración'),findsNothing);
    expect(preferences.saved,'B');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Mis clubes'),findsOneWidget);
    singleClub=true;
    preferences.saved=null;
    await tester.pumpWidget(const SizedBox.shrink());
    await mount(tester,session,preferences:preferences);
    expect(find.byTooltip('Cambiar de club'),findsOneWidget);
    expect(preferences.saved,'A');
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });

  testWidgets('Superadmin explicitly grants self membership without inheriting club administration',(tester) async{
    var joined=false;
    final session=await makeSession((request) async{
      final current=club('A',member:joined);
      if(request.method=='PUT'){
        expect(request.url.path,'/v1/admin/clubs/A/members/viewer');
        expect(jsonDecode(request.body),{'is_admin':false,'can_broadcast':true});
        joined=true;
        return response({'member':{}});
      }
      if(request.url.path=='/v1/clubs')return response(batch(joined?[current]:[]));
      if(request.url.path=='/v1/admin/clubs')return response(batch([current]));
      return response({'club':current});
    },global:true);
    await mount(tester,session,preferences:MemoryClubPreferences());
    await tester.tap(find.byTooltip('Gestión de la plataforma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Club A'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Abrir vista del club'));
    await tester.tap(find.text('Abrir vista del club'));
    await tester.pumpAndSettle();
    expect(find.text('Sin permisos asignados'),findsOneWidget);
    expect(find.text('Administración'),findsNothing);
    await tester.tap(find.text('Abrir gestión del club'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mis permisos en este club'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile,'Transmisor'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Abrir vista del club'));
    await tester.tap(find.text('Abrir vista del club'));
    await tester.pumpAndSettle();
    expect(find.text('Transmisor'),findsOneWidget);
    expect(find.text('Administración'),findsNothing);
    for(var i=0;i<3;i++){await tester.binding.handlePopRoute();await tester.pumpAndSettle();}
    expect(find.text('Club A'),findsOneWidget);
    expect(find.text('Todavía no tenés\nclubes asociados'),findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });

  testWidgets('A rejected session clears the entire authenticated management stack',(tester) async{
    var expired=false;
    final session=await makeSession((request) async{
      if(expired)return response({'error':{'code':'unauthorized'}},401);
      if(request.url.path=='/v1/clubs')return response(batch([]));
      if(request.url.path=='/v1/admin/clubs')return response(batch([club('A',member:false)]));
      return response({'club':club('A',member:false)});
    },global:true);
    await mount(tester,session,authGate:true);
    await tester.tap(find.byTooltip('Gestión de la plataforma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Club A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'Updated club');
    expired=true;
    await tester.tap(find.widgetWithText(TextButton,'Guardar'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog),findsNothing);
    expect(find.text('Iniciar sesión'),findsOneWidget);
    expect(find.text('Gestionar club'),findsNothing);
    expect(await session.store.read(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    session.dispose();
  });
}
