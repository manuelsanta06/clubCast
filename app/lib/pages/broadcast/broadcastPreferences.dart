// ignore_for_file: file_names
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:rtmp_streaming/rtmp_streaming.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'broadcastSettings.dart';

class BroadcastPreferences{
  BroadcastPreferences({this.preferences});

  static const key='broadcast.settings';
  final SharedPreferencesAsync? preferences;
  late final SharedPreferencesAsync store=preferences??SharedPreferencesAsync();

  Future<BroadcastSettings> load(List<CameraVideoMode> modes) async{
    final defaults=BroadcastSettings.forModes(modes);
    try{
      final stored=await store.getString(key);
      if(stored==null)return defaults;
      final data=jsonDecode(stored);
      if(data is! Map<String,dynamic>)return defaults;
      final resolution=modes.firstWhere(
        (mode)=>data['width'] is int && data['height'] is int &&
          mode.width==data['width'] && mode.height==data['height'],
        orElse:()=>defaults.resolution,
      );
      final fps=data['fps'];
      final bitrate=data['bitrateKbps'];
      return BroadcastSettings(
        resolution:resolution,
        fps:resolution.preferredFrameRate(fps is int && fps>0?fps:defaults.fps),
        bitrateKbps:bitrate is int && bitrate>=100 && bitrate<=20000
          ?bitrate:defaults.bitrateKbps,
        countdown:data['countdown'] is bool?data['countdown']:defaults.countdown,
      );
    }catch(error){
      debugPrint('Broadcast preferences load failed: $error');
      return defaults;
    }
  }

  Future<void> save(BroadcastSettings settings)=>store.setString(key,jsonEncode({
    'width':settings.resolution.width,
    'height':settings.resolution.height,
    'fps':settings.fps,
    'bitrateKbps':settings.bitrateKbps,
    'countdown':settings.countdown,
  }));
}
