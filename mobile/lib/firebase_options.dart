import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Firebase options are not configured for web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('Firebase options are configured only for Android and iOS.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
      apiKey: 
'AIzaSyDCeOVgwLmj0qvJ5D1Ix50cUtlShb_-ONA'
,
      appId: 
'1:655981086648:android:ded03e2d0102ca1e54314d'
,
      messagingSenderId: 
'655981086648'
,
      projectId: 
'familia-em-casa-3cc3b'
,
      databaseURL: 
'https://familia-em-casa-3cc3b-default-rtdb.firebaseio.com'
,
      storageBucket: 
'familia-em-casa-3cc3b.firebasestorage.app'
,
  );

  static const FirebaseOptions ios = FirebaseOptions(
      apiKey: 
'AIzaSyDdsUh0gtCWglcwxIgljTnZ_RwcLwhsJH4'
,
      appId: 
'1:655981086648:ios:423a69d1c19f0fe854314d'
,
      messagingSenderId: 
'655981086648'
,
      projectId: 
'familia-em-casa-3cc3b'
,
      databaseURL: 
'https://familia-em-casa-3cc3b-default-rtdb.firebaseio.com'
,
      storageBucket: 
'familia-em-casa-3cc3b.firebasestorage.app'
,
      iosBundleId: 
'br.com.familia.familiaLocalizacao'
,
  );
}
