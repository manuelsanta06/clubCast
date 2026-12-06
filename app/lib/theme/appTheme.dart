// ignore_for_file: file_names
import 'package:flutter/material.dart';

abstract final class AppTheme{
  static const background=Color(0xFF10131D);
  static const surface=Color(0xFF1C2230);
  static const text=Color(0xFFF5F5F7);
  static const muted=Color(0xFFB0B3C0);
  static const accent=Color(0xFFBBA2EE);
  static const onAccent=Color(0xFF23163D);
  static const outline=Color(0xFF41495E);
  static const danger=Color(0xFFFFB4AB);
  static const gutter=24.0;
  static const fieldGap=16.0;
  static const sectionGap=32.0;
  static const contentWidth=440.0;
  static const listWidth=720.0;
  static const controlRadius=12.0;
  static const title=TextStyle(fontSize:32,height:1.25,fontWeight:FontWeight.w700,
    letterSpacing:-0.6,color:text);
  static const heading=TextStyle(fontSize:20,height:1.4,fontWeight:FontWeight.w600,color:text);
  static const body=TextStyle(fontSize:16,height:1.5,color:text);
  static const secondary=TextStyle(fontSize:14,height:1.43,color:muted);
  static const caption=TextStyle(fontSize:12,height:1.33,color:muted);

  static ThemeData get dark{
    final scheme=ColorScheme.fromSeed(seedColor:accent,brightness:Brightness.dark).copyWith(
      primary:accent,onPrimary:onAccent,surface:background,onSurface:text,
      onSurfaceVariant:muted,outline:outline,error:danger,
    );
    final border=OutlineInputBorder(
      borderRadius:BorderRadius.circular(controlRadius),
      borderSide:const BorderSide(color:outline),
    );
    return ThemeData(brightness:Brightness.dark,colorScheme:scheme,
      scaffoldBackgroundColor:background,
      textTheme:const TextTheme(
        headlineLarge:title,headlineMedium:title,headlineSmall:heading,
        titleLarge:heading,titleMedium:body,titleSmall:secondary,
        bodyLarge:body,bodyMedium:secondary,bodySmall:caption,
        labelLarge:TextStyle(fontSize:16,height:1.5,fontWeight:FontWeight.w600),
        labelMedium:secondary,labelSmall:caption,
      ),
      appBarTheme:const AppBarTheme(backgroundColor:background,foregroundColor:text,
        surfaceTintColor:Colors.transparent,elevation:0),
      inputDecorationTheme:InputDecorationTheme(
        filled:true,fillColor:surface,border:border,enabledBorder:border,
        focusedBorder:border.copyWith(borderSide:const BorderSide(color:accent,width:2)),
        contentPadding:const EdgeInsets.all(fieldGap),
        floatingLabelStyle:const TextStyle(color:accent),
        errorMaxLines:3,
      ),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(
        minimumSize:const Size(48,56),padding:const EdgeInsets.symmetric(horizontal:gutter,vertical:fieldGap),
        shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(controlRadius)),
      )),
      textButtonTheme:TextButtonThemeData(style:TextButton.styleFrom(
        minimumSize:const Size(48,48),padding:const EdgeInsets.symmetric(horizontal:fieldGap,vertical:12),
      )),
      iconButtonTheme:IconButtonThemeData(style:IconButton.styleFrom(minimumSize:const Size(48,48))),
    );
  }
}
