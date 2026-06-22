import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

/// Enum for the image source selection.
enum ImageSourceOption { files, camera }

/// Lightweight file wrapper that works with both FilePicker and ImagePicker results.
class PickedFile {
  final String path;
  final String name;
  final String? extension;

  PickedFile({required this.path, required this.name, this.extension});

  factory PickedFile.fromPlatformFile(PlatformFile file) {
    return PickedFile(
      path: file.path!,
      name: file.name,
      extension: file.extension,
    );
  }

  factory PickedFile.fromXFile(XFile file) {
    final fileName = file.name;
    final ext = fileName.contains('.') ? fileName.split('.').last : null;
    return PickedFile(
      path: file.path,
      name: fileName,
      extension: ext,
    );
  }
}

/// Shows a modal bottom sheet with two options: "Choose from Files" and "Take Photo".
/// Returns the selected [ImageSourceOption] or null if dismissed.
Future<ImageSourceOption?> showImageSourceBottomSheet(BuildContext context) {
  return showModalBottomSheet<ImageSourceOption>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Text(
                'Select Source',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.folder, color: Colors.deepPurple),
                ),
                title: const Text('Choose from Files'),
                subtitle: const Text('Select documents from your device'),
                onTap: () => Navigator.pop(context, ImageSourceOption.files),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.camera_alt, color: Colors.deepPurple),
                ),
                title: const Text('Take Photo'),
                subtitle: const Text('Capture a photo using the camera'),
                onTap: () => Navigator.pop(context, ImageSourceOption.camera),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Captures a single photo via the camera. Returns a [PickedFile] or null if cancelled.
Future<PickedFile?> capturePhoto() async {
  final picker = ImagePicker();
  final xFile = await picker.pickImage(
    source: ImageSource.camera,
    imageQuality: 90,
  );
  if (xFile == null) return null;
  return PickedFile.fromXFile(xFile);
}

/// Captures multiple photos one by one via the camera.
/// After each capture, shows a dialog asking "Take Another?" or "Done".
/// Returns the list of captured [PickedFile]s (empty if none captured).
Future<List<PickedFile>> captureMultiplePhotos(BuildContext context) async {
  final picker = ImagePicker();
  final List<PickedFile> photos = [];

  while (true) {
    final xFile = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );

    if (xFile == null) {
      break;
    }

    photos.add(PickedFile.fromXFile(xFile));

    if (!context.mounted) break;
    final takeAnother = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${photos.length} photo(s) captured'),
        content: const Text('Would you like to take another photo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Done'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
            ),
            child: const Text('Take Another'),
          ),
        ],
      ),
    );

    if (takeAnother != true) break;
  }

  return photos;
}
