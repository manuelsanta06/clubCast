// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import 'broadcastScenes.dart';

class BroadcastSceneSelector extends StatelessWidget{
  const BroadcastSceneSelector({
    super.key,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    required this.accentColor,
  });

  final BroadcastScene selected;
  final bool enabled;
  final ValueChanged<BroadcastScene> onChanged;
  final Color accentColor;

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final options=[
      (scene:BroadcastScene.preMatch,label:l10n.scenePreMatch,icon:Icons.schedule),
      (scene:BroadcastScene.match,label:l10n.sceneMatch,icon:Icons.sports_soccer),
      (scene:BroadcastScene.penalty,label:l10n.sceneZoom,icon:Icons.zoom_in),
      (scene:BroadcastScene.halftime,label:l10n.sceneHalftime,icon:Icons.pause_circle_outline),
    ];
    return LayoutBuilder(builder:(context,constraints){
      final padding=constraints.maxHeight>=60?6.0:3.0;
      final buttonWidth=(constraints.maxWidth-padding*2)/options.length;
      final labelHeight=MediaQuery.textScalerOf(context).scale(14)*1.2;
      final showIcons=constraints.maxHeight-padding*2>=20+6+labelHeight+16 &&
        buttonWidth>=56;
      final selectedIndex=options.indexWhere((option)=>option.scene==selected);
      final borderRadius=BorderRadius.circular(14);

      return Padding(
        padding:EdgeInsets.all(padding),
        child:DecoratedBox(
          decoration:BoxDecoration(
            borderRadius:borderRadius,
            gradient:const LinearGradient(
              begin:Alignment.topCenter,end:Alignment.bottomCenter,
              colors:[Color(0xFF252D40),Color(0xFF151A28)],
            ),
            border:Border.all(color:Colors.white.withValues(alpha:0.16)),
          ),
          child:ClipRRect(borderRadius:borderRadius,child:Stack(fit:StackFit.expand,children:[
            for(var index=1;index<options.length;index++)
              if(index!=selectedIndex && index-1!=selectedIndex)
                Align(
                  alignment:Alignment(index*2/options.length-1,0),
                  child:FractionallySizedBox(heightFactor:0.45,child:SizedBox(
                    width:1,child:ColoredBox(color:Colors.white.withValues(alpha:0.12)),
                  )),
                ),
            AnimatedAlign(
              duration:const Duration(milliseconds:180),
              curve:Curves.easeOutCubic,
              alignment:Alignment(selectedIndex*2/(options.length-1)-1,0),
              child:FractionallySizedBox(widthFactor:1/options.length,heightFactor:1,
                child:Padding(padding:const EdgeInsets.all(3),child:DecoratedBox(
                  decoration:BoxDecoration(
                    borderRadius:BorderRadius.circular(11),
                    gradient:LinearGradient(
                      begin:Alignment.topLeft,end:Alignment.bottomRight,
                      colors:enabled?[
                        Color.lerp(accentColor,Colors.white,0.18)!,
                        accentColor,
                        Color.lerp(accentColor,Colors.black,0.3)!,
                      ]:const [Color(0xFF414356),Color(0xFF2C2E3D)],
                    ),
                    border:Border.all(color:Colors.white.withValues(alpha:enabled?0.3:0.1)),
                  ),
                )),
              ),
            ),
            Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              for(final option in options)
                Expanded(child:Semantics(
                  button:true,
                  selected:option.scene==selected,
                  enabled:enabled,
                  child:Tooltip(
                    message:option.label,
                    excludeFromSemantics:true,
                    child:Material(
                      color:Colors.transparent,
                      child:InkWell(
                        borderRadius:borderRadius,
                        onTap:enabled?(){
                          if(option.scene!=selected)onChanged(option.scene);
                        }:null,
                        child:Padding(
                          padding:const EdgeInsets.symmetric(horizontal:4),
                          child:Center(child:Column(
                            mainAxisSize:MainAxisSize.min,
                            children:[
                              if(showIcons)...[
                                Icon(option.icon,size:20,color:!enabled?Colors.white38:
                                  (option.scene==selected
                                    ?Color.lerp(accentColor,Colors.white,0.8)
                                    :const Color(0xFF929CB3))),
                                const SizedBox(height:6),
                              ],
                              Flexible(child:Text(option.label,
                                maxLines:1,
                                softWrap:false,
                                overflow:TextOverflow.ellipsis,
                                style:TextStyle(
                                  color:!enabled?Colors.white38:
                                    (option.scene==selected?Colors.white:const Color(0xFFB8C0D2)),
                                  fontSize:14,
                                  height:1.2,
                                  fontWeight:option.scene==selected
                                    ?FontWeight.w700:FontWeight.w500,
                                ),
                              )),
                            ],
                          )),
                        ),
                      ),
                    ),
                  ),
                )),
            ]),
          ])),
        ),
      );
    });
  }
}
