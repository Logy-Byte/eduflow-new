import 'dart:io';
import 'package:vector_graphics_compiler/vector_graphics_compiler.dart';
void main(){
 final input=Directory('tool/icons/source');
 final output=Directory('assets/icons/hugeicons')..createSync(recursive:true);
 var count=0;
 for(final file in input.listSync().whereType<File>().where((f)=>f.path.endsWith('.svg'))) {
   final name=file.uri.pathSegments.last;
   final bytes=encodeSvg(xml:file.readAsStringSync(),debugName:name,enableMaskingOptimizer:false,enableClippingOptimizer:false,enableOverdrawOptimizer:false);
   File('${output.path}/${name}.vec').writeAsBytesSync(bytes);count++;
 }
 print('Compiled $count icon vectors');
}
