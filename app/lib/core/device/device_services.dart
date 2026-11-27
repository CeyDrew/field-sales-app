import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Camera, files and one-off location behind one seam, so screens can be
/// tested without plugins.
class DeviceServices {
  const DeviceServices();

  /// Returns the stored file path, or null if the user backed out.
  Future<String?> takePhoto(String name) async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 70,
    );
    if (shot == null) return null;
    final target = await _proofFile('$name.jpg');
    await File(shot.path).copy(target.path);
    return target.path;
  }

  Future<String> saveBytes(String name, Uint8List bytes) async {
    final target = await _proofFile(name);
    await target.writeAsBytes(bytes, flush: true);
    return target.path;
  }

  /// Best effort: null when permission is denied or no fix comes quickly.
  /// The app works without location.
  Future<LatLng?> currentPosition() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } on Object {
      return null;
    }
  }

  Future<File> _proofFile(String name) async {
    final dir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'proofs'),
    );
    await dir.create(recursive: true);
    return File(p.join(dir.path, name));
  }
}

final deviceServicesProvider = Provider<DeviceServices>(
  (ref) => const DeviceServices(),
);
