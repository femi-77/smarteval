import 'package:eval/screens/home_screen.dart';
import 'package:eval/services/supabase_service.dart';
import 'package:eval/utils/image_source_helper.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'dart:math';
import 'dart:io';

final String baseUrl = dotenv.env['BASE_URL'] ?? "";

class OMRPage extends StatefulWidget {
  const OMRPage({super.key});

  @override
  State<OMRPage> createState() => _OMRPageState();
}

class _OMRPageState extends State<OMRPage> {
  // State variables to hold the selected file names and upload status
  PlatformFile? _answerKeyFile;
  List<File>? _croppedOMRSheets; // Changed to store cropped images as File objects
  List<PlatformFile>? _selectedOMRSheets;

  String? _answerKeyFileName;
  String? _omrSheetFileName;
  bool _answerKeyUploaded = false;
  bool _omrSheetUploaded = false;
  bool _isProcessingImages = false;

  // Add exam name controller and validation
  final TextEditingController _examNameController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _examNameController.dispose();
    super.dispose();
  }

  // Helper method to trim file names for display
  String _getDisplayFileName(String? fileName) {
    if (fileName == null) {
      return '';
    }
    const int maxLetters = 11;
    if (fileName.length > maxLetters) {
      return '${fileName.substring(0, maxLetters)}...';
    }
    return fileName;
  }

  // Method to handle file picking for the answer key and API call
  Future<void> _pickAnswerKey() async {
    final source = await showImageSourceBottomSheet(context);
    if (source == null) return;

    String userEmail = await SupabaseService().getSavedUserEmail();

    String? filePath;
    String? fileName;

    if (source == ImageSourceOption.camera) {
      final photo = await capturePhoto();
      if (photo == null) return;
      filePath = photo.path;
      fileName = photo.name;
    } else {
      try {
        FilePickerResult? result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'png'],
        );
        if (result != null && result.files.isNotEmpty) {
          final platformFile = result.files.first;
          if (platformFile.path == null) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to get file path. Please try a different file.'),
                ),
              );
            }
            return;
          }
          filePath = platformFile.path!;
          fileName = platformFile.name;
        }
      } catch (e) {
        print('Error picking file: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to open file picker. Please try again.'),
            ),
          );
        }
        return;
      }
    }

    if (filePath == null || fileName == null) {
      print('File picking canceled or no files selected.');
      return;
    }

    setState(() {
      _answerKeyFile = PlatformFile(name: fileName!, size: 0, path: filePath);
      _answerKeyFileName = fileName;
      _answerKeyUploaded = false;
    });

    var request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/process_omr_answer_key'),
    );

    request.fields['teacher_email'] = userEmail.isNotEmpty ? userEmail : 'teacher@example.com';

    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        filePath,
        filename: fileName,
      ),
    );

    try {
      var response = await request.send();
      var responseBody = await http.Response.fromStream(response);

      if (response.statusCode == 200) {
        setState(() {
          _answerKeyUploaded = true;
        });
      } else {
        setState(() {
          _answerKeyFile = null;
          _answerKeyFileName = null;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to upload answer key. Please try again.'),
            ),
          );
        }
      }
    } catch (e) {
      setState(() {
        _answerKeyFile = null;
        _answerKeyFileName = null;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Network error. Failed to connect to server.'),
          ),
        );
      }
    }
  }

  // Method to crop a single image using a custom cropper
  Future<File?> _cropImage(String imagePath, String fileName) async {
    final imageFile = File(imagePath);

    // Show a simple crop interface
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => ImageCropScreen(
          imagePath: imagePath,
          fileName: fileName,
        ),
      ),
    );

    if (result != null && result['cropped'] == true) {
      return result['file'] as File;
    }

    return imageFile; // Return original if cropping was cancelled
  }

  // Method to handle cropping multiple images
  Future<void> _cropSelectedImages() async {
    if (_selectedOMRSheets == null || _selectedOMRSheets!.isEmpty) {
      return;
    }

    setState(() {
      _isProcessingImages = true;
    });

    List<File> croppedFiles = [];

    try {
      for (int i = 0; i < _selectedOMRSheets!.length; i++) {
        final file = _selectedOMRSheets![i];
        if (file.path == null) continue;

        // For PDF files, we'll skip cropping
        if (file.extension?.toLowerCase() == 'pdf') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('PDF cropping not supported for ${file.name}. Using original file.'),
            ),
          );
          croppedFiles.add(File(file.path!));
          continue;
        }

        final croppedFile = await _cropImage(
            file.path!,
            'Image ${i + 1} - ${file.name}'
        );

        if (croppedFile != null) {
          croppedFiles.add(croppedFile);
        } else {
          // User cancelled cropping, use original file
          croppedFiles.add(File(file.path!));
        }
      }

      setState(() {
        _croppedOMRSheets = croppedFiles;
        _isProcessingImages = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${croppedFiles.length} images cropped successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }

      // Don't call API here - let user decide when to evaluate

    } catch (e) {
      setState(() {
        _isProcessingImages = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error cropping images: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Method to process OMR sheets after cropping
  Future<bool> _processOMRSheets() async {
    if (_croppedOMRSheets == null || _croppedOMRSheets!.isEmpty) {
      return false;
    }

    String userEmail = await SupabaseService().getSavedUserEmail();

    try {
      // Create API request to process OMR sheets
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/process_omr'),
      );

      request.fields['teacher_email'] = userEmail.isNotEmpty ? userEmail : 'teacher@example.com';

      // Add all cropped OMR sheet files with the key name 'images'
      for (int i = 0; i < _croppedOMRSheets!.length; i++) {
        final file = _croppedOMRSheets![i];
        request.files.add(
          await http.MultipartFile.fromPath(
            'images',
            file.path,
            filename: 'cropped_omr_sheet_$i.jpg',
          ),
        );
      }

      var response = await request.send();
      var responseBody = await http.Response.fromStream(response);

      if (response.statusCode == 200) {
        setState(() {
          _omrSheetUploaded = true;
        });
        print('OMR sheets processed successfully!');
        print('Process OMR response: ${responseBody.body}');
        return true;
      } else {
        print('Failed to process OMR sheets. Status code: ${response.statusCode}');
        print('Response body: ${responseBody.body}');
        return false;
      }
    } catch (e) {
      print('Error processing OMR sheets: $e');
      return false;
    }
  }

  // Modified method to handle file picking for OMR sheets (now includes cropping)
  Future<void> _pickOMRSheets() async {
    final source = await showImageSourceBottomSheet(context);
    if (source == null) return;

    List<PlatformFile> pickedFiles = [];

    if (source == ImageSourceOption.camera) {
      if (!mounted) return;
      final photos = await captureMultiplePhotos(context);
      pickedFiles = photos
          .map((p) => PlatformFile(name: p.name, size: 0, path: p.path))
          .toList();
    } else {
      try {
        FilePickerResult? result = await FilePicker.platform.pickFiles(
          allowMultiple: true,
          type: FileType.custom,
          allowedExtensions: ['pdf', 'jpg', 'png'],
        );
        if (result != null && result.files.isNotEmpty) {
          pickedFiles = result.files;
        }
      } catch (e) {
        print('Error picking files: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to open file picker. Please try again.'),
            ),
          );
        }
        return;
      }
    }

    if (pickedFiles.isNotEmpty) {
      setState(() {
        _selectedOMRSheets = pickedFiles;
        _omrSheetFileName = '${pickedFiles.length} sheet(s) selected';
        _omrSheetUploaded = false;
        _croppedOMRSheets = null;
      });

      // Check if any file path is null
      bool hasInvalidPath = pickedFiles.any((file) => file.path == null);
      if (hasInvalidPath) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to get file path for some files. Please try different files.'),
            ),
          );
        }
        setState(() {
          _selectedOMRSheets = null;
          _omrSheetFileName = null;
        });
        return;
      }

      // Show dialog to ask if user wants to crop images
      if (mounted) {
        final shouldCrop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Crop Images?'),
            content: const Text('Would you like to crop the selected OMR sheets to improve accuracy?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Skip Cropping'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Crop Images'),
              ),
            ],
          ),
        );

        if (shouldCrop == true) {
          await _cropSelectedImages();
        } else {
          setState(() {
            _croppedOMRSheets = pickedFiles
                .where((file) => file.path != null)
                .map((file) => File(file.path!))
                .toList();
          });
        }
      }
    } else {
      setState(() {
        _selectedOMRSheets = null;
        _omrSheetFileName = null;
        _omrSheetUploaded = false;
        _croppedOMRSheets = null;
      });
      print('File picking canceled or no files selected.');
    }
  }

  // Method to handle file submission with validation
  Future<void> _submitFiles() async {
    // First validate the form (exam name)
    if (!_formKey.currentState!.validate()) {
      return;
    }

    String userEmail = await SupabaseService().getSavedUserEmail();

    // Check if both answer key and OMR sheets have been selected
    if (_answerKeyFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please upload an answer key first.')),
      );
      return;
    }
    if (_croppedOMRSheets == null || _croppedOMRSheets!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select and process OMR sheets first.')),
      );
      return;
    }

    // Show a loading indicator
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      pageBuilder: (context, _, __) => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.deepPurple),
            SizedBox(height: 16),
            Text(
              'Processing OMR sheets...',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      ),
    );

    try {
      // Step 1: Call /process_omr endpoint first
      bool processSuccess = await _processOMRSheets();

      if (!processSuccess) {
        // Close loading dialog
        if (mounted) Navigator.of(context).pop();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to process OMR sheets. Please try again.'),
            ),
          );
        }
        return;
      }

      // Update loading message
      if (mounted) {
        Navigator.of(context).pop(); // Close current dialog
        showGeneralDialog(
          context: context,
          barrierDismissible: false,
          pageBuilder: (context, _, __) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Colors.deepPurple),
                SizedBox(height: 16),
                Text(
                  'Evaluating results...',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
              ],
            ),
          ),
        );
      }

      // Step 2: Call /evaluate_omr endpoint after successful processing
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/evaluate_omr'),
      );

      request.fields['teacher_email'] = userEmail.isNotEmpty ? userEmail : 'teacher@example.com';
      request.fields['exam_name'] = _examNameController.text.trim();

      // Send the request and wait for the response
      var response = await request.send();
      var responseBody = await http.Response.fromStream(response);

      // Close the loading dialog
      if (mounted) {
        Navigator.of(context).pop();
      }

      if (response.statusCode == 200) {
        print("Evaluation response:");
        print(responseBody.body);
        print('OMR evaluation completed successfully!');

        // Show success animation
        showGeneralDialog(
          context: context,
          barrierDismissible: false,
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (context, anim1, anim2) {
            return const SuccessAnimationDialog();
          },
        );

        // Navigate after animation
        Future.delayed(const Duration(milliseconds: 2000), () {
          if (mounted) {
            Navigator.of(context).pop(); // Close animation dialog
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => const HomeScreen(),
              ),
            );
          }
        });
      } else {
        print('Failed to evaluate OMR. Status code: ${response.statusCode}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to evaluate OMR. Please try again.'),
            ),
          );
        }
      }
    } catch (e) {
      print('Error during OMR processing/evaluation: $e');
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Network error. Failed to connect to server.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Column(
                    children: [
                      Text(
                        'OMR Scanner',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Upload your answer key and OMR sheets for automatic evaluation.',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: Colors.grey,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Exam Name Input Field
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: TextFormField(
                      controller: _examNameController,
                      decoration: const InputDecoration(
                        labelText: 'Exam Name *',
                        hintText: 'Enter exam name (e.g., Physics Test, Mid-term)',
                        border: InputBorder.none,
                        prefixIcon: Icon(Icons.quiz, color: Colors.deepPurple),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Exam name is required';
                        }
                        if (value.trim().length < 3) {
                          return 'Exam name must be at least 3 characters';
                        }
                        return null;
                      },
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ModernOcrSection for Answer Key
                  ModernOcrSection(
                    title: _answerKeyFileName != null
                        ? _getDisplayFileName(_answerKeyFileName)
                        : 'Add Answer Key',
                    subtitle: _answerKeyFileName != null
                        ? 'File: ${_getDisplayFileName(_answerKeyFileName)}'
                        : 'Upload Answer Key',
                    description:
                    'Upload the master answer key with correct answers marked.',
                    icon: Icons.key,
                    iconColor: Colors.deepPurple,
                    onTap: _pickAnswerKey,
                    isUploaded: _answerKeyUploaded,
                  ),

                  const SizedBox(height: 24),

                  // ModernOcrSection for OMR Sheets with processing indicator
                  Stack(
                    children: [
                      ModernOcrSection(
                        title: _omrSheetFileName ?? 'Add OMR Sheets',
                        subtitle: _omrSheetFileName != null
                            ? _omrSheetFileName!
                            : 'Upload Student OMR Sheets',
                        description: _answerKeyUploaded
                            ? 'Upload the filled OMR sheets from students for evaluation.'
                            : 'Please upload answer key first',
                        icon: Icons.scanner,
                        iconColor: _answerKeyUploaded ? Colors.deepPurple : Colors.grey,
                        onTap: _answerKeyUploaded && !_isProcessingImages ? _pickOMRSheets : () {},
                        isUploaded: _omrSheetUploaded,
                        isEnabled: _answerKeyUploaded, // Pass the enabled state
                      ),
                      if (_isProcessingImages)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    color: Colors.deepPurple,
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Processing Images...',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 48),

                  ElevatedButton(
                    onPressed: _submitFiles,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 40, vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Evaluate OMR',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ModernOcrSection widget (same as before)
class ModernOcrSection extends StatefulWidget {
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final bool isUploaded;
  final bool isEnabled; // Add this property

  const ModernOcrSection({
    super.key,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.isUploaded = false,
    this.isEnabled = true, // Default to enabled
  });

  @override
  State<ModernOcrSection> createState() => _ModernOcrSectionState();
}

class _ModernOcrSectionState extends State<ModernOcrSection>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.fastOutSlowIn,
      ),
    );

    if (widget.isUploaded) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant ModernOcrSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isUploaded && !oldWidget.isUploaded) {
      _controller.forward();
    } else if (!widget.isUploaded && oldWidget.isUploaded) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: widget.isEnabled ? 10 : 3, // Reduced elevation when disabled
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: InkWell(
        onTap: widget.isEnabled ? widget.onTap : null, // Only tap when enabled
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: widget.isEnabled ? Colors.grey[50] : Colors.grey[100], // Different background when disabled
          ),
          padding: const EdgeInsets.all(24.0),
          child: Stack(
            children: [
              Opacity(
                opacity: widget.isEnabled ? 1.0 : 0.5, // Reduced opacity when disabled
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: widget.iconColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        widget.icon,
                        size: 32,
                        color: widget.iconColor,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.subtitle,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.description,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Animated checkmark
              Positioned(
                top: 0,
                right: 0,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white,
                        width: 2,
                      ),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Success Animation Dialog (same as before)
class SuccessAnimationDialog extends StatefulWidget {
  const SuccessAnimationDialog({super.key});

  @override
  State<SuccessAnimationDialog> createState() => _SuccessAnimationDialogState();
}

class _SuccessAnimationDialogState extends State<SuccessAnimationDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _SuccessPainter(animationValue: _controller.value),
            size: const Size(80, 80),
          );
        },
      ),
    );
  }
}

// Success Painter (same as before)
class _SuccessPainter extends CustomPainter {
  final double animationValue;

  _SuccessPainter({required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2;

    // Circle paint
    final circlePaint = Paint()
      ..color = Colors.lightGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;

    // Circle animation (0.0 to 0.7)
    if (animationValue <= 0.7) {
      final circleSweepAngle = 2 * pi * (animationValue / 0.7);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        circleSweepAngle,
        false,
        circlePaint,
      );
    } else {
      canvas.drawCircle(center, radius, circlePaint);
    }

    // Checkmark paint
    final checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;

    // Checkmark animation (0.7 to 1.0)
    if (animationValue >= 0.7) {
      final checkProgress = (animationValue - 0.7) / 0.3;
      final path = Path();
      path.moveTo(center.dx - radius * 0.4, center.dy + radius * 0.1);
      path.lineTo(center.dx - radius * 0.1, center.dy + radius * 0.4);
      path.lineTo(center.dx + radius * 0.4, center.dy - radius * 0.3);

      final pathMetrics = path.computeMetrics();
      for (final metric in pathMetrics) {
        final extractPath = metric.extractPath(0, metric.length * checkProgress);
        canvas.drawPath(extractPath, checkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    final oldPainter = oldDelegate as _SuccessPainter;
    return oldPainter.animationValue != animationValue;
  }
}

// Custom Image Crop Screen
// Replace your existing ImageCropScreen class with this complete implementation

class ImageCropScreen extends StatefulWidget {
  final String imagePath;
  final String fileName;

  const ImageCropScreen({
    super.key,
    required this.imagePath,
    required this.fileName,
  });

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  Rect? cropRect;
  Size? imageSize;
  Size? containerSize;
  bool isLoading = true;
  img.Image? originalImage;
  bool isDragging = false;
  bool isResizing = false;
  Offset? lastPanPosition;
  GlobalKey imageKey = GlobalKey();
  String? activeHandle;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    try {
      final imageFile = File(widget.imagePath);
      final imageBytes = await imageFile.readAsBytes();
      originalImage = img.decodeImage(imageBytes);

      setState(() {
        isLoading = false;
      });

      // Wait a bit longer for the image to render
      Future.delayed(const Duration(milliseconds: 300), () {
        _initializeCropRect();
      });
    } catch (e) {
      print('Error loading image: $e');
      Navigator.pop(context);
    }
  }

  void _initializeCropRect() {
    final RenderBox? renderBox = imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null && originalImage != null) {
      final containerSize = renderBox.size;

      // Calculate actual image display size considering BoxFit.contain
      final imageAspectRatio = originalImage!.width / originalImage!.height;
      final containerAspectRatio = containerSize.width / containerSize.height;

      Size displaySize;
      Offset imageOffset;

      if (imageAspectRatio > containerAspectRatio) {
        // Image is wider than container
        displaySize = Size(containerSize.width, containerSize.width / imageAspectRatio);
        imageOffset = Offset(0, (containerSize.height - displaySize.height) / 2);
      } else {
        // Image is taller than container
        displaySize = Size(containerSize.height * imageAspectRatio, containerSize.height);
        imageOffset = Offset((containerSize.width - displaySize.width) / 2, 0);
      }

      setState(() {
        this.containerSize = containerSize;
        this.imageSize = displaySize;

        // Initialize crop rect within the actual image bounds
        final margin = displaySize.width * 0.1;
        final cropHeight = displaySize.height * 0.6;
        final cropTop = imageOffset.dy + (displaySize.height - cropHeight) / 2;

        cropRect = Rect.fromLTWH(
          imageOffset.dx + margin,
          cropTop,
          displaySize.width - (margin * 2),
          cropHeight,
        );
      });
    }
  }

  String? _getHandleAtPosition(Offset position) {
    if (cropRect == null) return null;

    const handleSize = 40.0; // Larger touch area for mobile

    final handles = {
      'top-left': cropRect!.topLeft,
      'top-right': cropRect!.topRight,
      'bottom-left': cropRect!.bottomLeft,
      'bottom-right': cropRect!.bottomRight,
    };

    for (final entry in handles.entries) {
      final handleRect = Rect.fromCenter(
        center: entry.value,
        width: handleSize,
        height: handleSize,
      );
      if (handleRect.contains(position)) {
        return entry.key;
      }
    }
    return null;
  }

  bool _isWithinImageBounds(Offset position) {
    if (imageSize == null || containerSize == null) return false;

    final imageAspectRatio = originalImage!.width / originalImage!.height;
    final containerAspectRatio = containerSize!.width / containerSize!.height;

    Offset imageOffset;
    if (imageAspectRatio > containerAspectRatio) {
      imageOffset = Offset(0, (containerSize!.height - imageSize!.height) / 2);
    } else {
      imageOffset = Offset((containerSize!.width - imageSize!.width) / 2, 0);
    }

    final imageRect = Rect.fromLTWH(
      imageOffset.dx,
      imageOffset.dy,
      imageSize!.width,
      imageSize!.height,
    );

    return imageRect.contains(position);
  }

  void _onPanStart(DragStartDetails details) {
    if (cropRect == null || !_isWithinImageBounds(details.localPosition)) return;

    lastPanPosition = details.localPosition;
    activeHandle = _getHandleAtPosition(details.localPosition);

    setState(() {
      if (activeHandle != null) {
        isResizing = true;
        isDragging = false;
      } else if (cropRect!.contains(details.localPosition)) {
        isDragging = true;
        isResizing = false;
      }
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (cropRect == null || containerSize == null || lastPanPosition == null) return;

    final delta = details.localPosition - lastPanPosition!;

    setState(() {
      if (isResizing && activeHandle != null) {
        _resizeCropRect(delta);
      } else if (isDragging) {
        _moveCropRect(delta);
      }
    });

    lastPanPosition = details.localPosition;
  }

  void _resizeCropRect(Offset delta) {
    if (cropRect == null || containerSize == null || imageSize == null) return;

    // Get image bounds
    final imageAspectRatio = originalImage!.width / originalImage!.height;
    final containerAspectRatio = containerSize!.width / containerSize!.height;

    Offset imageOffset;
    if (imageAspectRatio > containerAspectRatio) {
      imageOffset = Offset(0, (containerSize!.height - imageSize!.height) / 2);
    } else {
      imageOffset = Offset((containerSize!.width - imageSize!.width) / 2, 0);
    }

    final imageBounds = Rect.fromLTWH(
      imageOffset.dx,
      imageOffset.dy,
      imageSize!.width,
      imageSize!.height,
    );

    double newLeft = cropRect!.left;
    double newTop = cropRect!.top;
    double newWidth = cropRect!.width;
    double newHeight = cropRect!.height;

    const minSize = 80.0;

    switch (activeHandle) {
      case 'top-left':
        newLeft = (cropRect!.left + delta.dx).clamp(imageBounds.left, cropRect!.right - minSize);
        newTop = (cropRect!.top + delta.dy).clamp(imageBounds.top, cropRect!.bottom - minSize);
        newWidth = cropRect!.right - newLeft;
        newHeight = cropRect!.bottom - newTop;
        break;
      case 'top-right':
        newTop = (cropRect!.top + delta.dy).clamp(imageBounds.top, cropRect!.bottom - minSize);
        newWidth = (cropRect!.width + delta.dx).clamp(minSize, imageBounds.right - cropRect!.left);
        newHeight = cropRect!.bottom - newTop;
        break;
      case 'bottom-left':
        newLeft = (cropRect!.left + delta.dx).clamp(imageBounds.left, cropRect!.right - minSize);
        newWidth = cropRect!.right - newLeft;
        newHeight = (cropRect!.height + delta.dy).clamp(minSize, imageBounds.bottom - cropRect!.top);
        break;
      case 'bottom-right':
        newWidth = (cropRect!.width + delta.dx).clamp(minSize, imageBounds.right - cropRect!.left);
        newHeight = (cropRect!.height + delta.dy).clamp(minSize, imageBounds.bottom - cropRect!.top);
        break;
    }

    cropRect = Rect.fromLTWH(newLeft, newTop, newWidth, newHeight);
  }

  void _moveCropRect(Offset delta) {
    if (cropRect == null || containerSize == null || imageSize == null) return;

    // Get image bounds
    final imageAspectRatio = originalImage!.width / originalImage!.height;
    final containerAspectRatio = containerSize!.width / containerSize!.height;

    Offset imageOffset;
    if (imageAspectRatio > containerAspectRatio) {
      imageOffset = Offset(0, (containerSize!.height - imageSize!.height) / 2);
    } else {
      imageOffset = Offset((containerSize!.width - imageSize!.width) / 2, 0);
    }

    final imageBounds = Rect.fromLTWH(
      imageOffset.dx,
      imageOffset.dy,
      imageSize!.width,
      imageSize!.height,
    );

    final newLeft = (cropRect!.left + delta.dx).clamp(
        imageBounds.left,
        imageBounds.right - cropRect!.width
    );
    final newTop = (cropRect!.top + delta.dy).clamp(
        imageBounds.top,
        imageBounds.bottom - cropRect!.height
    );

    cropRect = Rect.fromLTWH(newLeft, newTop, cropRect!.width, cropRect!.height);
  }

  void _onPanEnd(DragEndDetails details) {
    setState(() {
      isDragging = false;
      isResizing = false;
      activeHandle = null;
    });
    lastPanPosition = null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Crop: ${widget.fileName}',
          style: const TextStyle(fontSize: 16),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context, {
                'cropped': false,
                'file': File(widget.imagePath),
              });
            },
            child: const Text(
              'Skip',
              style: TextStyle(color: Colors.white),
            ),
          ),
          TextButton(
            onPressed: isLoading ? null : _cropImage,
            child: const Text(
              'Crop',
              style: TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: isLoading
          ? const Center(
        child: CircularProgressIndicator(color: Colors.deepPurple),
      )
          : LayoutBuilder(
        builder: (context, constraints) {
          return Center(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth,
                maxHeight: constraints.maxHeight * 0.85,
              ),
              child: Stack(
                children: [
                  Image.file(
                    File(widget.imagePath),
                    key: imageKey,
                    fit: BoxFit.contain,
                  ),
                  Positioned.fill(
                    child: GestureDetector(
                      onPanStart: _onPanStart,
                      onPanUpdate: _onPanUpdate,
                      onPanEnd: _onPanEnd,
                      child: cropRect != null
                          ? CustomPaint(
                        painter: CropOverlayPainter(
                          cropRect: cropRect!,
                          activeHandle: activeHandle,
                          isResizing: isResizing,
                          isDragging: isDragging,
                        ),
                        size: Size.infinite,
                      )
                          : Container(),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.all(16),
        color: Colors.black,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Drag corners to resize • Drag inside to move',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context, {
                          'cropped': false,
                          'file': File(widget.imagePath),
                        });
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey[800],
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text('Use Original'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: isLoading ? null : _cropImage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: isLoading
                          ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                          : const Text('Crop & Use'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _cropImage() async {
    if (originalImage == null || cropRect == null || imageSize == null || containerSize == null) return;

    setState(() {
      isLoading = true;
    });

    try {
      // Calculate image offset
      final imageAspectRatio = originalImage!.width / originalImage!.height;
      final containerAspectRatio = containerSize!.width / containerSize!.height;

      Offset imageOffset;
      if (imageAspectRatio > containerAspectRatio) {
        imageOffset = Offset(0, (containerSize!.height - imageSize!.height) / 2);
      } else {
        imageOffset = Offset((containerSize!.width - imageSize!.width) / 2, 0);
      }

      // Convert crop rect to image coordinates
      final relativeRect = Rect.fromLTWH(
        cropRect!.left - imageOffset.dx,
        cropRect!.top - imageOffset.dy,
        cropRect!.width,
        cropRect!.height,
      );

      final scaleX = originalImage!.width / imageSize!.width;
      final scaleY = originalImage!.height / imageSize!.height;

      final imageCropRect = Rect.fromLTWH(
        (relativeRect.left * scaleX).clamp(0, originalImage!.width.toDouble()),
        (relativeRect.top * scaleY).clamp(0, originalImage!.height.toDouble()),
        (relativeRect.width * scaleX).clamp(1, originalImage!.width.toDouble()),
        (relativeRect.height * scaleY).clamp(1, originalImage!.height.toDouble()),
      );

      final croppedImage = img.copyCrop(
        originalImage!,
        x: imageCropRect.left.toInt(),
        y: imageCropRect.top.toInt(),
        width: imageCropRect.width.toInt(),
        height: imageCropRect.height.toInt(),
      );

      final tempDir = Directory.systemTemp;
      final tempFile = File('${tempDir.path}/cropped_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tempFile.writeAsBytes(img.encodeJpg(croppedImage, quality: 90));

      if (mounted) {
        Navigator.pop(context, {
          'cropped': true,
          'file': tempFile,
        });
      }
    } catch (e) {
      print('Error cropping image: $e');
      setState(() {
        isLoading = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error cropping image: $e')),
        );
      }
    }
  }
}

class CropOverlayPainter extends CustomPainter {
  final Rect cropRect;
  final String? activeHandle;
  final bool isResizing;
  final bool isDragging;

  CropOverlayPainter({
    required this.cropRect,
    this.activeHandle,
    this.isResizing = false,
    this.isDragging = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw dark overlay everywhere except crop area
    final overlayPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;

    final overlayPaint = Paint()..color = Colors.black.withOpacity(0.75);
    canvas.drawPath(overlayPath, overlayPaint);

    // Draw crop rectangle border
    final borderPaint = Paint()
      ..color = isDragging ? Colors.orange : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRect(cropRect, borderPaint);

    // Draw corner handles
    final handleSize = 24.0;
    final handles = {
      'top-left': cropRect.topLeft,
      'top-right': cropRect.topRight,
      'bottom-left': cropRect.bottomLeft,
      'bottom-right': cropRect.bottomRight,
    };

    for (final entry in handles.entries) {
      final isActive = entry.key == activeHandle;

      // Handle fill
      final handlePaint = Paint()
        ..color = isActive ? Colors.orange : Colors.deepPurple
        ..style = PaintingStyle.fill;

      // Handle border
      final handleBorderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;

      canvas.drawCircle(entry.value, handleSize / 2, handlePaint);
      canvas.drawCircle(entry.value, handleSize / 2, handleBorderPaint);
    }

    // Draw grid lines (rule of thirds)
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.5)
      ..strokeWidth = 1;

    // Vertical lines
    for (int i = 1; i < 3; i++) {
      final x = cropRect.left + (cropRect.width * i / 3);
      canvas.drawLine(
        Offset(x, cropRect.top),
        Offset(x, cropRect.bottom),
        gridPaint,
      );
    }

    // Horizontal lines
    for (int i = 1; i < 3; i++) {
      final y = cropRect.top + (cropRect.height * i / 3);
      canvas.drawLine(
        Offset(cropRect.left, y),
        Offset(cropRect.right, y),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    final oldPainter = oldDelegate as CropOverlayPainter;
    return oldPainter.cropRect != cropRect ||
        oldPainter.activeHandle != activeHandle ||
        oldPainter.isResizing != isResizing ||
        oldPainter.isDragging != isDragging;
  }
}