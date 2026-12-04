import 'dart:async';
import 'package:rtmp_streaming/rtmp_streaming.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/widgets/glintedButton.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'broadcastScenes.dart';
import 'broadcastSceneSelector.dart';
import 'broadcastInfo.dart';
import 'broadcastSettings.dart';
import 'broadcastPreferences.dart';
import 'broadcastSession.dart';
import 'broadcastConfirmation.dart';

abstract final class BroadcastColors{
  //BG
  static const background =Color(0xFF10131D);
  static const surface    =Color(0xFF22283A);

  //Colors
  static const primary  =Color(0xFF7656B3);
  static const positive =Color(0xFF249D48);
  static const negative =Color(0xFFC83C42);
  static const grey     =Color(0xFF424242);

  //Text
  static const text         =Color(0xFFF5F5F7);
  static const textSecondary=Color(0xFFB0B3C0);
}

class BroadcastPage extends StatefulWidget{
  const new({super.key});

  @override
  State<BroadcastPage> createState()=>_BroadcastPageState();
}

class _BroadcastPageState extends State<BroadcastPage> with WidgetsBindingObserver{
  final streamUrl='rtmp://192.168.1.25:1935';
  final streamKey='test';

  final _cameraController=CameraController(
    ResolutionPreset.high,
    enableAudio:true,
  );

  String? _cameraError;
  bool _audioMuted=false;
  bool _changingAudio=false;
  bool _settingsOpen=false;
  bool _confirmationOpen=false,_leaving=false;
  bool _videoModesReady=false;
  List<CameraVideoMode> videoModes=const [];
  BroadcastSettings settings=const BroadcastSettings();
  final preferences=BroadcastPreferences();
  bool get _settingsLocked=>_cameraController.value.isStreaming==true ||
    _cameraController.value.isRecordingVideo==true ||
    session.active || session.busy;
  bool get _exitProtected=>session.active || session.busy || session.stopFailed ||
    _cameraController.value.isStreaming==true;
  BroadcastState get state=>_cameraError!=null?BroadcastState.failed:
    (!_videoModesReady?BroadcastState.connecting:session.state);
  late final BroadcastSession session;
  String? _lastBroadcastError;
  late final BroadcastScenes scenes;

  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_setScreenAwake(true));
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    scenes=BroadcastScenes(_cameraController,localizations:()=>AppLocalizations.of(context)!);
    scenes.addListener(_onScenesChanged);
    session=BroadcastSession(_cameraController,localizations:()=>AppLocalizations.of(context)!);
    session.addListener(_onSessionChanged);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      //DeviceOrientation.landscapeRight,
    ]);
    _initializeCamera();
  }
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_setScreenAwake(false));
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    scenes.removeListener(_onScenesChanged);
    scenes.dispose();
    session.removeListener(_onSessionChanged);
    session.dispose();
    _cameraController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed){
      unawaited(_setScreenAwake(true));
    }else if(state==AppLifecycleState.paused || state==AppLifecycleState.hidden){
      unawaited(_setScreenAwake(false));
    }
  }

  Future<void> _setScreenAwake(bool enabled) async{
    try{
      await WakelockPlus.toggle(enable:enabled);
    }catch(error){
      debugPrint('Screen wakelock failed: $error');
    }
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return PopScope(
      canPop:!_exitProtected,
      onPopInvokedWithResult:(didPop,result){
        if(!didPop)unawaited(_leavePage());
      },
      child:Scaffold(backgroundColor:BroadcastColors.background,body:SafeArea(left:false,right:false,child:
      Row(spacing:5,children:[
        Expanded(flex:60,child:Column(mainAxisAlignment:MainAxisAlignment.end,children:[
          ValueListenableBuilder<CameraValue>(
            valueListenable:_cameraController,
            builder:(context,value,child){
              if(_cameraError!=null){
                return Text(l10n.cameraUnavailable);
              }

              if(value.isInitialized!=true || !_videoModesReady){
                return const CircularProgressIndicator();
              }

              return AspectRatio(
                aspectRatio:value.aspectRatio,
                child:CameraPreview(_cameraController,onCreated:scenes.setup),
              );
            },
          ),
          Expanded(child:BroadcastSceneSelector(
            selected:scenes.scene,
            enabled:scenes.ready&&!scenes.changing,
            onChanged:scenes.changeScene,
            accentColor:BroadcastColors.primary,
          )),
        ])),
        Expanded(flex:40,child:Column(spacing:6,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          //SizedBox(height:8),
          //TOP BAR
          Row(spacing:5,children:[
            _buildBroadcastControl(),
            const Spacer(),
            Tooltip(
              message:_audioMuted?l10n.microphoneEnable:l10n.microphoneMute,
              child:GlintedButton(
                onPressed:scenes.ready&&!_changingAudio&&
                    state!=BroadcastState.connecting&&state!=BroadcastState.stopping
                  ?_toggleMicrophone:null,
                mainColor:_changingAudio?BroadcastColors.grey:
                  (_audioMuted?BroadcastColors.negative:BroadcastColors.positive),
                padding:EdgeInsets.all(5),
                borderRadius:BorderRadius.circular(10),
                child:Icon(_changingAudio?Icons.more_horiz:(_audioMuted?Icons.mic_off:Icons.mic)),
              ),
            ),
            GlintedButton(
              onPressed:(){},
              mainColor:Colors.yellow.shade700,
              padding:EdgeInsets.all(5),
              borderRadius:BorderRadius.circular(10),
              child:Icon(Icons.qr_code),
            ),
            GlintedButton(
              onPressed:scenes.ready && !scenes.changing &&
                  state!=BroadcastState.connecting && state!=BroadcastState.stopping
                ?_showSettings:null,
              mainColor:Colors.yellow,
              padding:EdgeInsets.all(5),
              borderRadius:BorderRadius.circular(10),
              child:Icon(Icons.settings),
            )
          ]),
          //INFO
          _buildInfo(),
          //GOLES
          Row(spacing:5,children:[
            Expanded(child:AspectRatio(aspectRatio:1,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.changeGoals(home:true,delta:1):null,
              mainColor:BroadcastColors.positive,
              child:Text(l10n.goalAdjustment('+1',l10n.homeTeamShort)),
            ))),
            Expanded(child:AspectRatio(aspectRatio:1,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.changeGoals(home:true,delta:-1):null,
              mainColor:BroadcastColors.negative,
              child:Text(l10n.goalAdjustment('-1',l10n.homeTeamShort))
            ))),
            Expanded(child:AspectRatio(aspectRatio:1,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.changeGoals(home:false,delta:1):null,
              mainColor:BroadcastColors.positive,
              child:Text(l10n.goalAdjustment('+1',l10n.awayTeamShort))
            ))),
            Expanded(child:AspectRatio(aspectRatio:1,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.changeGoals(home:false,delta:-1):null,
              mainColor:BroadcastColors.negative,
              child:Text(l10n.goalAdjustment('-1',l10n.awayTeamShort))
            ))),
          ]),
          //TIME
          Row(spacing:5,children:[
            Expanded(child:AspectRatio(aspectRatio:1/1.25,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.adjustTime(60):null,
              mainColor:BroadcastColors.positive,
              child:Text(l10n.timeAdjustment('+60')),
            ))),
            Expanded(child:AspectRatio(aspectRatio:1/1.25,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.adjustTime(1):null,
              mainColor:BroadcastColors.positive,
              child:Text(l10n.timeAdjustment('+1'))
            ))),
            Expanded(child:AspectRatio(aspectRatio:1/1.25,child:GlintedButton(
              onPressed:scenes.ready?scenes.toggleClock:null,
              mainColor:scenes.running?BroadcastColors.negative:BroadcastColors.positive,
              child:Icon(scenes.running?Icons.pause:Icons.play_arrow),
            ))),
            Expanded(child:AspectRatio(aspectRatio:1/1.25,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.adjustTime(-60):null,
              mainColor:BroadcastColors.negative,
              child:Text(l10n.timeAdjustment('-60'))
            ))),
            Expanded(child:AspectRatio(aspectRatio:1/1.25,child:GlintedButton(
              onPressed:scenes.ready?()=>scenes.adjustTime(-1):null,
              mainColor:BroadcastColors.negative,
              child:Text(l10n.timeAdjustment('-1'))
            ))),
          ]),
        ])),
      ])
    )));
  }

  Widget _buildInfo(){
    if(scenes.ready&&scenes.error==null){
      return BroadcastInfo(homeGoals:scenes.homeGoals,awayGoals:scenes.awayGoals,time:scenes.time);
    }
    return AspectRatio(aspectRatio:4,child:GlintedButton(
      onPressed:!scenes.ready&&!scenes.changing?scenes.setup:null,
      mainColor:scenes.error==null?BroadcastColors.grey:BroadcastColors.negative,
      child:Text(scenes.error??AppLocalizations.of(context)!.scoreboardPreparing,
        textAlign:TextAlign.center),
    ));
  }

  void _onScenesChanged(){
    if(mounted)setState((){});
  }

  Future<void> _initializeCamera()async{
    setState((){_cameraError=null;});
    try{
      final cameras=await availableCameras();

      if(!mounted)return;

      final l10n=AppLocalizations.of(context)!;
      final rearCamera=cameras.firstWhere(
        (camera)=>camera.lensDirection==CameraLensDirection.back,
        orElse:()=>throw StateError(l10n.cameraUnavailable),
      );

      if(_cameraController.value.isInitialized!=true){
        await _cameraController.initialize(rearCamera);
      }
      final modes=await availableVideoModes(rearCamera);
      if(!mounted)return;
      final initialSettings=await preferences.load(modes);
      if(!mounted)return;
      await initialSettings.apply(_cameraController,streaming:false);
      if(!mounted)return;
      scenes.configureClock(countdown:initialSettings.countdown);
      setState((){
        videoModes=modes;
        settings=initialSettings;
        _videoModesReady=true;
      });
    }catch(error){
      if(!mounted)return;
      debugPrint('Camera initialization failed: $error');
      setState((){_cameraError='could not open camera: $error';});
    }
  }

  void _onSessionChanged(){
    if(!mounted)return;
    setState((){});
    final error=session.error;
    if(error!=null && error!=_lastBroadcastError){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(error)));
    }
    _lastBroadcastError=error;
  }

  Widget _buildBroadcastControl(){
    final l10n=AppLocalizations.of(context)!;
    switch (state){
      case BroadcastState.idle:
        return GlintedButton(
          onPressed:scenes.ready && !scenes.changing && session.canStart?_startStreaming:null,
          mainColor:BroadcastColors.positive,
          padding:EdgeInsets.symmetric(vertical:5,horizontal:3),
          child:Row(children:[Icon(Icons.play_arrow),Text(l10n.broadcastAction)]),
        );

      case BroadcastState.live:
      case BroadcastState.reconnecting:
        return GlintedButton(
          onPressed:_stopStreaming,
          mainColor:BroadcastColors.negative,
          padding:EdgeInsets.symmetric(vertical:5,horizontal:3),
          child:Row(children:state==BroadcastState.live?[
            Icon(Icons.cell_tower),
            Text(l10n.broadcastLive)
          ]:[
            SizedBox.square(
              dimension:IconTheme.of(context).size,
              child:const CircularProgressIndicator(strokeWidth:2),
            ),
            SizedBox(width:5),
            Text(l10n.broadcastReconnecting),
          ]),
        );

      case BroadcastState.connecting:
        return GlintedButton(
          onPressed:_videoModesReady?_stopStreaming:null,
          mainColor:_videoModesReady?BroadcastColors.negative:BroadcastColors.grey,
          padding:EdgeInsets.symmetric(vertical:5,horizontal:3),
          child:Row(children:[
            SizedBox.square(dimension:IconTheme.of(context).size,
              child:const CircularProgressIndicator(strokeWidth:2)),
            SizedBox(width:5),
            Text(_videoModesReady?l10n.broadcastConnecting:l10n.cameraPreparing),
          ]),
        );

      case BroadcastState.stopping:
        return GlintedButton(
          onPressed:null,
          mainColor:BroadcastColors.grey,
          padding:EdgeInsets.symmetric(vertical:5,horizontal:3),
          child:Row(children:[
            SizedBox.square(
              dimension:IconTheme.of(context).size,
              child:const CircularProgressIndicator(strokeWidth:2),
            ),
            Text(l10n.broadcastStopping),
          ]),
        );

      case BroadcastState.failed:
        return GlintedButton(
          onPressed:session.canStart && !scenes.changing?_retryStreaming:null,
          mainColor:BroadcastColors.positive,
          padding:EdgeInsets.symmetric(vertical:5,horizontal:3),
          child:Text(session.stopFailed?l10n.retryStopBroadcast:l10n.retry),
        );
    }
  }

  Future<void> _showSettings()async{
    if(_settingsOpen)return;
    _settingsOpen=true;
    try{
      await showDialog<void>(
        context:context,barrierDismissible:false,barrierColor:Colors.black54,
        builder:(context)=>BroadcastSettingsDialog(
          settings:settings,modes:videoModes,camera:_cameraController,
          isLocked:()=>_settingsLocked,onApply:_applySettings,
        ),
      );
    }finally{
      _settingsOpen=false;
    }
  }

  Future<void> _applySettings(BroadcastSettings next)async{
    final previous=settings;
    final streaming=_settingsLocked;
    if(!videoModes.any((mode)=>mode==next.resolution && mode.frameRates.contains(next.fps))){
      throw ArgumentError('This resolution/FPS combination is not supported.');
    }
    if(streaming && (next.resolution!=previous.resolution || next.fps!=previous.fps)){
      throw StateError('Stop streaming before changing resolution or FPS.');
    }
    try{
      await next.apply(_cameraController,streaming:streaming);
    }catch(error){
      // A platform call can fail after changing part of the encoder configuration.
      try{
        await previous.apply(_cameraController,
          streaming:_settingsLocked);
      }catch(restoreError){
        debugPrint('Broadcast settings restore failed: $restoreError');
      }
      rethrow;
    }
    if(mounted){
      scenes.configureClock(countdown:next.countdown);
      setState((){
        settings=next;
      });
    }
    try{
      await preferences.save(next);
    }catch(error){
      // Applying the camera settings succeeded; a storage error must not undo it.
      debugPrint('Broadcast preferences save failed: $error');
      if(mounted){
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:Text(AppLocalizations.of(context)!.broadcastSettingsNotSaved),
        ));
      }
    }
  }

  Future<void> _toggleMicrophone()async{
    if(_changingAudio)return;
    final muted=!_audioMuted;
    setState((){_changingAudio=true;});
    try{
      await _cameraController.setAudioMuted(muted);
      if(!mounted)return;
      setState((){_audioMuted=muted;});
    }catch(error){
      debugPrint('Microphone toggle failed: $error');
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:Text(AppLocalizations.of(context)!.microphoneChangeFailed),
      ));
    }finally{
      if(mounted)setState((){_changingAudio=false;});
    }
  }

  Future<void> _startStreaming()async{
    if(_leaving || !_videoModesReady || !scenes.ready || scenes.changing || !session.canStart)return;
    if(!await _confirm(BroadcastConfirmation.start))return;
    if(!mounted || _leaving || !scenes.ready || scenes.changing || !session.canStart)return;
    await session.start(url:'$streamUrl/$streamKey',settings:settings);
  }

  Future<void> _stopStreaming()async{
    if(_leaving || !_exitProtected || session.state==BroadcastState.stopping)return;
    if(!await _confirm(BroadcastConfirmation.stop))return;
    if(mounted && _exitProtected && session.state!=BroadcastState.stopping){
      await session.stop();
    }
  }

  Future<bool> _confirm(BroadcastConfirmation action) async{
    if(_confirmationOpen || _leaving)return false;
    _confirmationOpen=true;
    try{
      return await confirmBroadcast(context,action);
    }finally{
      _confirmationOpen=false;
    }
  }

  Future<void> _leavePage()async{
    if(_leaving || _confirmationOpen || session.state==BroadcastState.stopping)return;
    if(!await _confirm(BroadcastConfirmation.leave))return;
    if(!mounted)return;
    _leaving=true;
    try{
      await session.stop();
      if(!mounted || session.state!=BroadcastState.idle)return;
      // Let PopScope rebuild after stopping before popping the page.
      await WidgetsBinding.instance.endOfFrame;
      if(!mounted)return;
      final navigator=Navigator.of(context);
      if(navigator.canPop()){
        navigator.pop();
      }else{
        await SystemNavigator.pop();
      }
    }finally{
      _leaving=false;
    }
  }

  Future<void> _retryStreaming()async{
    if(!_videoModesReady){
      await _initializeCamera();
      return;
    }
    if(!scenes.ready)await scenes.setup();
    if(mounted && scenes.ready && !scenes.changing){
      if(session.stopFailed){
        await _stopStreaming();
      }else{
        await _startStreaming();
      }
    }
  }
}
