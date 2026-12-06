// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import 'clubWidgets.dart';

class ClubPagedList<T> extends StatefulWidget{
  const ClubPagedList({super.key,required this.fetch,required this.itemBuilder,
    required this.empty,required this.errorTitle,this.onLoaded});
  final Future<ClubBatch<T>> Function(String after) fetch;
  final Widget Function(T item) itemBuilder;
  final Widget empty;
  final String errorTitle;
  final ValueChanged<ClubBatch<T>>? onLoaded;
  @override
  ClubPagedListState<T> createState()=>ClubPagedListState<T>();
}

class ClubPagedListState<T> extends State<ClubPagedList<T>>{
  List<T>? items;
  String cursor='';
  ApiFailure? error;
  bool busy=false;
  int generation=0;

  @override
  void initState(){super.initState();reload();}

  Future<void> reload()=>load(reset:true);

  Future<void> load({bool reset=false}) async{
    if(busy && !reset)return;
    final ticket=++generation;
    final after=reset?'':cursor;
    setState((){busy=true;error=null;if(reset){items=null;}});
    try{
      final batch=await widget.fetch(after);
      if(!mounted || ticket!=generation)return;
      if(batch.nextCursor.isNotEmpty && batch.nextCursor==after)throw const ApiFailure('server_error');
      setState((){items=[if(!reset)...?items,...batch.items];cursor=batch.nextCursor;busy=false;});
      if(reset)widget.onLoaded?.call(batch);
    }on ApiFailure catch(failure){
      if(mounted && ticket==generation)setState((){error=failure;busy=false;if(failure.status==403 || failure.status==404)items=null;});
    }
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    if(items==null){
      if(error!=null)return ClubMessage(title:widget.errorTitle,error:error,onRetry:reload);
      return Center(child:CircularProgressIndicator(semanticsLabel:l10n.clubLoading));
    }
    return RefreshIndicator(onRefresh:reload,child:LayoutBuilder(builder:(context,size){
      if(items!.isEmpty){return ListView(physics:const AlwaysScrollableScrollPhysics(),children:[
        SizedBox(height:size.maxHeight,child:widget.empty),
      ]);}
      return ListView.separated(
        physics:const AlwaysScrollableScrollPhysics(),itemCount:items!.length+1,
        separatorBuilder:(_,index)=>index<items!.length-1?const Divider(height:1):const SizedBox.shrink(),
        itemBuilder:(context,index){
          if(index<items!.length)return widget.itemBuilder(items![index]);
          if(cursor.isEmpty && error==null)return const SizedBox(height:AppTheme.fieldGap);
          return Padding(padding:const EdgeInsets.all(AppTheme.fieldGap),child:Column(children:[
            AuthError(error),
            if(busy)CircularProgressIndicator(semanticsLabel:l10n.clubLoading)
            else TextButton(onPressed:load,child:Text(error==null?l10n.clubLoadMore:l10n.retry)),
          ]));
        },
      );
    }));
  }
}
