import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PhotoAttachmentScreen extends StatefulWidget {
  const PhotoAttachmentScreen ( { super.key } ) ;
  @override State < PhotoAttachmentScreen > createState () => _PhotoAttachmentScreenState () ;
}

//  STATE -------------------------------------
class _PhotoAttachmentScreenState extends State<PhotoAttachmentScreen>
{
  final ImagePicker _imagePicker = ImagePicker();
  XFile? _image;

  Future <void> GetFromGallery () async
  {
    XFile? outputImage = await _imagePicker.pickImage ( source: ImageSource.gallery ) ;
    setState ( () { _image = outputImage ; } ) ; // write
  }

  Future <void> GetFromCamera () async
  {
    XFile? outputImage = await _imagePicker.pickImage ( source: ImageSource.camera ) ;
    setState ( () { _image = outputImage ; } ) ; // write
  }

  void ReturnToForm () { Navigator.pop ( context , _image ) ; }


  @override Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text ('Adjuntando foto al producto:'),
      ),
      body: SizedBox (
        width: double.infinity ,
        child: Column (
          crossAxisAlignment: CrossAxisAlignment.center ,
          mainAxisAlignment: MainAxisAlignment.center ,
          spacing: 20 ,

          children: [
            if ( _image != null )
              Container (
                height: 400 ,
                width: 800 ,
                child : Image.file ( File ( _image!.path ) ) ,
              ) ,
          ],
        ) ,
      ) ,

      bottomNavigationBar: BottomNavigationBar (
        items: < BottomNavigationBarItem > [
          const BottomNavigationBarItem (
            icon: Icon ( Icons.photo ) ,
            label: 'Galería' ,
          ) ,
          const BottomNavigationBarItem (
            icon: Icon ( Icons.camera_alt_rounded ) ,
            label: 'Foto' ,
          ) ,
          if ( _image != null ) const BottomNavigationBarItem (
            icon: Icon ( Icons.check_circle ) ,
            label: 'Aceptar' ,
          ) ,
        ],
        currentIndex: 0 , // 0 = galeria , 1 = foto , 2 = aceptar
        selectedItemColor: Colors.indigo ,
        onTap: ( int index ) async {
            switch ( index )
            {
              case 0 : await GetFromGallery () ; break ;
              case 1 : await GetFromCamera () ; break ;
              case 2 : ReturnToForm () ; break ;
            }

          } ,
      ),
    );
  }
}