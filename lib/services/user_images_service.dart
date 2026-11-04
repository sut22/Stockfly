import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

class UserImagesService
{
  final SupabaseClient _client ;
  UserImagesService ( this._client ) ;


  Future < void > UploadPhotoToBucket ( String productSku, XFile image ) async
  {
    try
    {
      final bytes = await image.readAsBytes () ;
      final compressedBytes = await FlutterImageCompress.compressWithList (
        bytes ,
        minWidth: 1600 ,
        minHeight: 1600 ,
        quality: 80 ,
        format: CompressFormat.jpeg ,
      ) ;

      final filePath = "productPhotos/${ productSku }/image.jpg";

      await _client.storage.from ( 'ProductPhotos' ).uploadBinary (
        filePath ,
        compressedBytes ,
        fileOptions: const FileOptions(
          contentType: 'image/jpeg',
          upsert: true,
        ),
      ) ;
    }
    catch ( error )
    {
      debugPrint ( 'Upload failed: $error' );
      rethrow;
    }
  }


  Future < XFile > RecievePhotoFromBucket ( String productSku ) async
  {
    final Uint8List imageBytes = await _client.storage.from ( "ProductPhotos" )
        .download( "productPhotos/$productSku/image.jpg" ) ;

    final directory = await getTemporaryDirectory () ; // carpeta temporal para poner los bytes en una imagen y pasarla
    final imageDirectory = Directory ( "${directory.path}/productPhotos/$productSku" ) ;
    await imageDirectory.create ( recursive: true ) ;

    final file = File ( "${ imageDirectory.path }/image.jpg" ) ; // escibir el XFile
    await file.writeAsBytes ( imageBytes , flush: true ) ;

    return XFile (
      file.path,
      mimeType: 'image/jpeg',
    ) ;
  }






}