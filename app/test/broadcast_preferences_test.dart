import 'package:app/pages/broadcast/broadcastPreferences.dart';
import 'package:app/pages/broadcast/broadcastSettings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rtmp_streaming/rtmp_streaming.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryPreferences extends Fake implements SharedPreferencesAsync{
  MemoryPreferences(this.values,{this.readFails=false});

  final Map<String,String> values;
  final bool readFails;

  @override
  Future<String?> getString(String key) async{
    if(readFails)throw StateError('Storage unavailable');
    return values[key];
  }

  @override
  Future<void> setString(String key,String value) async{
    values[key]=value;
  }
}

void main(){
  const hd=CameraVideoMode(width:1280,height:720,frameRates:[15,25,30,60]);
  const fullHd=CameraVideoMode(width:1920,height:1080,frameRates:[15,25,30]);
  const small=CameraVideoMode(width:640,height:480,frameRates:[15,30]);
  late Map<String,String> disk;
  late BroadcastPreferences preferences;

  setUp((){
    disk={};
    preferences=BroadcastPreferences(preferences:MemoryPreferences(disk));
  });

  test('settings survive recreating the preferences instance',() async{
    await preferences.save(const BroadcastSettings(
      resolution:fullHd,fps:25,bitrateKbps:4500,countdown:true,
    ));
    final reopened=BroadcastPreferences(preferences:MemoryPreferences(disk));
    final settings=await reopened.load(const [hd,fullHd]);
    expect(settings.resolution,same(fullHd));
    expect(settings.fps,25);
    expect(settings.bitrateKbps,4500);
    expect(settings.countdown,isTrue);
  });

  test('unsupported resolution and FPS fall back without losing independent settings',() async{
    await preferences.save(const BroadcastSettings(
      resolution:hd,fps:60,bitrateKbps:2500,countdown:true,
    ));
    final settings=await preferences.load(const [small]);
    expect(settings.resolution,same(small));
    expect(settings.fps,30);
    expect(settings.bitrateKbps,2500);
    expect(settings.countdown,isTrue);
  });

  test('corrupt data or a storage failure use defaults without blocking startup',() async{
    disk[BroadcastPreferences.key]='{broken';
    for(final store in [MemoryPreferences(disk),MemoryPreferences(disk,readFails:true)]){
      final settings=await BroadcastPreferences(preferences:store).load(const [fullHd,hd]);
      expect(settings.resolution,same(hd));
      expect(settings.fps,30);
      expect(settings.bitrateKbps,3000);
      expect(settings.countdown,isFalse);
    }
  });

}
