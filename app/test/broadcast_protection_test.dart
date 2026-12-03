import 'package:app/l10n/app_localizations.dart';
import 'package:app/pages/broadcast/broadcast.dart';
import 'package:app/pages/broadcast/broadcastConfirmation.dart';
import 'package:app/pages/broadcast/broadcastSession.dart';
import 'package:app/pages/broadcast/broadcastSettings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class WakelockTestCodec extends StandardMessageCodec{
  const WakelockTestCodec();

  @override
  Object? readValueOfType(int type,ReadBuffer buffer)=>
    type==129?readValue(buffer):super.readValueOfType(type,buffer);
}

void main(){
  final binding=TestWidgetsFlutterBinding.ensureInitialized();
  final messenger=binding.defaultBinaryMessenger;
  const cameraChannel=MethodChannel('com.rtmp_streaming');
  const wakeChannel='dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';
  late List<bool> awake;
  late List<String> nativeCalls;
  late List<String> systemCalls;
  late bool failStop;

  setUp((){
    awake=[];
    nativeCalls=[];
    systemCalls=[];
    failStop=false;
    messenger.setMockMessageHandler(wakeChannel,(data) async{
      final message=const WakelockTestCodec().decodeMessage(data) as List;
      awake.add((message.single as List).single as bool);
      return const StandardMessageCodec().encodeMessage([null]);
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform,(call) async{
      systemCalls.add(call.method);
      return null;
    });
    messenger.setMockMethodCallHandler(cameraChannel,(call) async{
      nativeCalls.add(call.method);
      // Navigation tests leave the native preview unmounted.
      if(call.method=='availableCameras')return <Map<String,Object?>>[];
      if(call.method=='getCapabilities'){
        return {
          'backend':'test','protocols':['rtmp'],'videoCodecs':['h264'],'audioCodecs':['aac'],
          'features':<String,bool>{},
        };
      }
      if(call.method=='stopStreaming' && failStop){
        throw PlatformException(code:'stopFailed');
      }
      return null;
    });
  });

  tearDown((){
    messenger.setMockMessageHandler(wakeChannel,null);
    messenger.setMockMethodCallHandler(cameraChannel,null);
    messenger.setMockMethodCallHandler(SystemChannels.platform,null);
  });

  Widget app(Widget home)=>MaterialApp(
    localizationsDelegates:AppLocalizations.localizationsDelegates,
    supportedLocales:AppLocalizations.supportedLocales,
    locale:const Locale('es'),
    home:home,
  );

  for(final action in BroadcastConfirmation.values){
    for(final accept in [false,true]){
      testWidgets('${action.name} confirmation returns $accept without replacing the page',(tester) async{
        bool? result;
        await tester.pumpWidget(app(Builder(builder:(context)=>Scaffold(
          body:TextButton(onPressed:() async{
            result=await confirmBroadcast(context,action);
          },child:const Text('Open')),
        ))));
        final page=tester.element(find.byType(Scaffold));
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final l10n=AppLocalizations.of(tester.element(find.byType(AlertDialog)))!;
        final label=!accept?l10n.cancel:switch(action){
          BroadcastConfirmation.start=>l10n.startBroadcast,
          BroadcastConfirmation.stop=>l10n.stopBroadcast,
          BroadcastConfirmation.leave=>l10n.stopBroadcastAndLeave,
        };
        expect(result,isNull);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(result,accept);
        expect(find.byType(AlertDialog),findsNothing);
        expect(tester.element(find.byType(Scaffold)),same(page));
      });
    }
  }

  Future<BroadcastSession> openPage(WidgetTester tester,{bool nested=false}) async{
    tester.view.physicalSize=const Size(1200,700);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(nested?Builder(builder:(context)=>Scaffold(
      body:TextButton(onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(
        builder:(_)=>const BroadcastPage(),
      )),child:const Text('Open page')),
    )):const BroadcastPage()));
    if(nested){
      await tester.tap(find.text('Open page'));
    }
    await tester.pumpAndSettle();
    final dynamic page=tester.state(find.byType(BroadcastPage));
    return page.session as BroadcastSession;
  }

  Future<void> start(BroadcastSession session,WidgetTester tester) async{
    session.camera.value=session.camera.value.copyWith(isInitialized:true);
    await session.start(url:'rtmp://test.invalid/live/key',settings:const BroadcastSettings());
    session.camera.value=session.camera.value.copyWith(event:{'eventType':'success'});
    await tester.pumpAndSettle();
    expect(session.state,BroadcastState.live);
    nativeCalls.clear();
  }

  Future<void> back(WidgetTester tester) async{
    await binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async{
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  testWidgets('screen stays awake on the page, is restored on resume and released on disposal',(tester) async{
    await openPage(tester);
    expect(awake.last,isTrue);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(awake.last,isFalse);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(awake.last,isTrue);
    await close(tester);
    expect(awake.last,isFalse);
  });

  testWidgets('canceling exit keeps the transmission and page alive',(tester) async{
    final session=await openPage(tester);
    await start(session,tester);
    await back(tester);
    expect(find.text('¿Salir de la transmisión?'),findsOneWidget);
    expect(nativeCalls, isNot(contains('stopStreaming')));
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(session.state,BroadcastState.live);
    expect(find.byType(BroadcastPage),findsOneWidget);
    expect(systemCalls,isNot(contains('SystemNavigator.pop')));
    await close(tester);
  });

  for(final nested in [false,true]){
    testWidgets('confirmed exit stops before leaving ${nested?'a pushed page':'the root page'}',(tester) async{
      final session=await openPage(tester,nested:nested);
      await start(session,tester);
      await back(tester);
      await tester.tap(find.text('Detener y salir'));
      await tester.pumpAndSettle();
      expect(nativeCalls,contains('stopStreaming'));
      if(nested){
        expect(find.byType(BroadcastPage),findsNothing);
        expect(find.text('Open page'),findsOneWidget);
        expect(systemCalls,isNot(contains('SystemNavigator.pop')));
      }else{
        expect(session.state,BroadcastState.idle);
        expect(systemCalls,contains('SystemNavigator.pop'));
      }
      await close(tester);
    });
  }

  testWidgets('failed stop prevents leaving and permits another attempt',(tester) async{
    final session=await openPage(tester,nested:true);
    await start(session,tester);
    failStop=true;
    await back(tester);
    await tester.tap(find.text('Detener y salir'));
    await tester.pumpAndSettle();
    expect(session.stopFailed,isTrue);
    expect(find.byType(BroadcastPage),findsOneWidget);
    expect(systemCalls,isNot(contains('SystemNavigator.pop')));
    failStop=false;
    await back(tester);
    await tester.tap(find.text('Detener y salir'));
    await tester.pumpAndSettle();
    expect(find.byType(BroadcastPage),findsNothing);
    await close(tester);
  });
}
