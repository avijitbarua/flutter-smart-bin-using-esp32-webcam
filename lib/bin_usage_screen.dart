import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_classic/flutter_blue_classic.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:path_provider/path_provider.dart';
import 'Database/database_helper.dart';
class BinUsageScreen extends StatefulWidget {
  const BinUsageScreen({super.key});

  @override
  State<BinUsageScreen> createState() => _BinUsageScreenState();
}

class _BinUsageScreenState extends State<BinUsageScreen> {
  Uint8List? _imageData;
  List<DetectedObject> _detectedObjects = [];
  bool _isLoading = false;
  String _statusMessage = 'Initializing...';
  final List<int> _buffer = [];
  int _expectedImageSize = 0;
  Uint8List? _pendingImageBytes;
  StreamSubscription<Uint8List>? _inputSubscription;
  ObjectDetector? _objectDetector;
  Size? _imageSize;
  Timer? _timeoutTimer; // For image transfer
  BluetoothConnection? _connection;
  Map<String, dynamic>? _user;
  BluetoothDevice? _device;

  // --- NEW: Session Timer Variables ---
  Timer? _sessionTimer;
  int _sessionTimeLeft = 30; // 30-second session
  // ------------------------------------

  @override
  void initState() {
    super.initState();
    _initializeObjectDetector();
  }

  // --- NEW: dispose() method ---
  @override
  void dispose() {
    // Cancel all timers and subscriptions to prevent memory leaks
    _inputSubscription?.cancel();
    _timeoutTimer?.cancel();
    _sessionTimer?.cancel();
    _objectDetector?.close(); // Good practice to close the detector
    super.dispose();
  }
  // -----------------------------

  Future<void> _initializeObjectDetector() async {
    _objectDetector = ObjectDetector(
      options: ObjectDetectorOptions(
        mode: DetectionMode.single,
        classifyObjects: true,
        multipleObjects: true,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    // This guard clause prevents the setup logic from running more than once.
    if (_user != null) return;

    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    _device = args?['device'] as BluetoothDevice?;
    _connection = args?['connection'] as BluetoothConnection?;
    Map<String, dynamic>? user = args?['user'] as Map<String, dynamic>?;

    if (user == null) {
      final userId = await DatabaseHelper.instance.getLoggedInUserId();
      if (userId != null) {
        // Use the existing helper method
        user = await DatabaseHelper.instance.getUserById(userId);
      }
    }

    if (mounted) {
      setState(() {
        _user = user;
        _statusMessage =
        user == null ? 'Please log in to continue' : 'Initializing...';
      });
      if (_user == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to use the Smart Recycle Bin')),
          );
          Navigator.pushReplacementNamed(context, '/login');
        });
      } else if (_device == null ||
          _connection == null ||
          !_connection!.isConnected) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please connect to a Smart Recycle Bin device')),
          );
          Navigator.pushReplacementNamed(context, '/bluetooth_scan',
              arguments: {'user': _user});
        });
      } else {
        // --- Connection is successful, start listener and timer ---
        _setupBluetoothListener();
        _startSessionTimer();
        // --------------------------------------------------------
      }
    }
  }

  // --- NEW: Session Timer Logic ---
  void _startSessionTimer() {
    _sessionTimer?.cancel(); // Cancel any existing timer
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_sessionTimeLeft > 0) {
        if (mounted) {
          setState(() {
            _sessionTimeLeft--;
          });
        }
      } else {
        // --- TIME'S UP ---
        timer.cancel();
        _inputSubscription?.cancel();
        _connection?.close(); // Actively close the connection

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Session timed out. Please reconnect.'),
              backgroundColor: Colors.red,
            ),
          );
          Navigator.pushReplacementNamed(context, '/bluetooth_scan',
              arguments: {'user': _user});
        }
      }
    });
  }
  // --------------------------------

  void _setupBluetoothListener() {
    _inputSubscription?.cancel();
    _inputSubscription = _connection!.input?.listen(
          (Uint8List data) {
        if (kDebugMode) {
          print(
              'Received ${data.length} bytes: ${data.sublist(0, data.length > 20 ? 20 : data.length)}');
        }
        _buffer.addAll(data);
        _processBuffer();
      },
      onDone: () {
        if (mounted) {
          setState(() {
            _statusMessage = 'Disconnected from Smart Recycle Bin';
            _isLoading = false;
          });
          _sessionTimer?.cancel(); // Stop timer on disconnect
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Connection closed')),
          );
          Navigator.pushReplacementNamed(context, '/bluetooth_scan',
              arguments: {'user': _user});
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() {
            _statusMessage = 'Connection error: $error';
            _isLoading = false;
          });
          _sessionTimer?.cancel(); // Stop timer on error
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Connection error: $error')),
          );
          Navigator.pushReplacementNamed(context, '/bluetooth_scan',
              arguments: {'user': _user});
        }
      },
    );
    setState(() {
      _statusMessage = 'Connected to ${_device!.name ?? "Smart Recycle Bin"}';
    });
  }

  void _processBuffer() {
    if (_expectedImageSize == 0) {
      String bufferString = utf8.decode(_buffer, allowMalformed: true);
      if (kDebugMode) {
        print('Buffer string: $bufferString');
      }
      if (!bufferString.contains('\n')) return;

      int newlineIndex = bufferString.indexOf('\n');
      String header = bufferString.substring(0, newlineIndex).trim();
      if (kDebugMode) {
        print('Header: $header');
      }

      if (header.startsWith('START_IMG:')) {
        try {
          int size = int.parse(header.split(':')[1]);
          setState(() {
            _expectedImageSize = size;
            _imageData = null;
            _pendingImageBytes = null;
            _statusMessage = 'Receiving image ($size bytes)...';
            _isLoading = true;
          });
          _buffer.removeRange(0, newlineIndex + 1);

          _timeoutTimer?.cancel();
          _timeoutTimer = Timer(const Duration(seconds: 10), () {
            if (mounted) {
              setState(() {
                _statusMessage = 'Image transfer timed out';
                _isLoading = false;
                _expectedImageSize = 0;
                _buffer.clear();
                _pendingImageBytes = null;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Image transfer timed out')),
              );
            }
          });
        } catch (e) {
          if (mounted) {
            setState(() {
              _statusMessage = 'Invalid image header';
              _isLoading = false;
            });
            _buffer.clear();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Invalid image header')),
            );
          }
        }
      } else if (header == 'CAPTURE_FAIL') {
        if (mounted) {
          setState(() {
            _statusMessage = 'Smart Recycle Bin failed to capture image';
            _isLoading = false;
          });
          _buffer.removeRange(0, newlineIndex + 1);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Smart Recycle Bin failed to capture image')),
          );
        }
      } else {
        // This is where an error could happen on 2nd capture if buffer not cleared
        if (mounted) {
          setState(() {
            _statusMessage = 'Unknown header received';
          });
          _buffer.removeRange(0, newlineIndex + 1); // Clear the bad header
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unknown header: $header')),
          );
        }
      }
      return;
    }

    if (_expectedImageSize > 0 &&
        _buffer.length >= _expectedImageSize &&
        _pendingImageBytes == null) {
      _pendingImageBytes =
          Uint8List.fromList(_buffer.sublist(0, _expectedImageSize));
      _buffer.removeRange(0, _expectedImageSize);
      setState(() {
        _statusMessage = 'Image received, waiting for footer...';
      });
      _saveImageForDebug(_pendingImageBytes!);
    }

    String remainingString = utf8.decode(_buffer, allowMalformed: true);
    int endIndex = remainingString.indexOf('END_IMG');
    if (endIndex != -1) {
      if (_pendingImageBytes != null) {
        if (mounted) {
          setState(() {
            _imageData = _pendingImageBytes;
            _pendingImageBytes = null;
            _expectedImageSize = 0;
            _isLoading = false;
            _statusMessage = 'Image received!';
          });
          _timeoutTimer?.cancel();
          int removeLength = endIndex + 7;
          if (endIndex + 7 < remainingString.length &&
              remainingString[endIndex + 7] == '\n') {
            removeLength += 1;
          }
          _buffer.removeRange(0, removeLength);
          _detectObjects(_imageData!);
        }
      } else {
        if (mounted) {
          setState(() {
            _statusMessage = 'Received footer without image data';
            _isLoading = false;
          });
          _buffer.clear();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Image data incomplete')),
          );
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _statusMessage = _pendingImageBytes != null
              ? 'Waiting for footer...'
              : 'Receiving image... (${_buffer.length}/$_expectedImageSize)';
        });
      }
    }
  }

  Future<void> _saveImageForDebug(Uint8List imageBytes) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final debugFile = File(
          '${tempDir.path}/debug_image_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await debugFile.writeAsBytes(imageBytes, flush: true);
      print('Debug image saved to ${debugFile.path}');
    } catch (e) {
      print('Failed to save debug image: $e');
    }
  }

  Future<void> _detectObjects(Uint8List imageBytes) async {
    if (_objectDetector == null || !mounted) {
      setState(() {
        _statusMessage = 'Object detector not initialized';
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Object detector not initialized')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = 'Detecting objects...';
    });

    try {
      // Decode JPEG to get image size
      final codec = await ui.instantiateImageCodec(imageBytes);
      final frame = await codec.getNextFrame();
      final uiImage = frame.image;
      _imageSize = Size(uiImage.width.toDouble(), uiImage.height.toDouble());
      uiImage.dispose();
      codec.dispose();

      // Save image to persistent storage
      final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final imagePath =
      await DatabaseHelper.instance.saveImage(imageBytes, timestamp);

      // Write JPEG to a temp file for object detection
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}/esp32_cam_$timestamp.jpg');
      await tempFile.writeAsBytes(imageBytes, flush: true);

      final inputImage = InputImage.fromFilePath(tempFile.path);

      final detectedObjects = await _objectDetector!.processImage(inputImage);
      int objectCount = detectedObjects.length;
      int pointsEarned = objectCount * 10;

      // Save points and history if user is logged in
      if (_user != null) {
        final userId = _user!['id'] as int;
        await DatabaseHelper.instance.addPoints(userId, pointsEarned);
        await DatabaseHelper.instance
            .addHistoryEntry(userId, objectCount, pointsEarned, imagePath);
        print('Saved $pointsEarned points and history for user_id: $userId');
      }

      if (mounted) {
        setState(() {
          _detectedObjects = detectedObjects;
          _statusMessage = _user != null
              ? '$objectCount object(s) detected. Earned $pointsEarned points!'
              : '$objectCount object(s) detected. Log in to save points.';
          _isLoading = false;
        });

        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Objects Detected'),
            content: Text(_user != null
                ? 'Detected $objectCount object(s). You earned $pointsEarned points!'
                : 'Detected $objectCount object(s). Log in to save your points.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
              TextButton(
                onPressed: () => Navigator.pushReplacementNamed(
                  context,
                  '/home',
                  arguments: {'user': _user},
                ),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        );
      }

      await tempFile.delete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Detection failed: $e';
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Detection error: $e')),
        );
      }
    }
  }

  void _captureImage() {
    if (_connection == null || !_connection!.isConnected || _user == null) {
      setState(() {
        _statusMessage = _user == null
            ? 'Please log in to continue'
            : 'Not connected to Smart Recycle Bin';
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_user == null
              ? 'Please log in to use the Smart Recycle Bin'
              : 'Please connect to a Smart Recycle Bin device'),
        ),
      );
      if (_user == null) {
        Navigator.pushReplacementNamed(context, '/login');
      } else {
        Navigator.pushReplacementNamed(context, '/bluetooth_scan',
            arguments: {'user': _user});
      }
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = 'Requesting image capture...';
      _pendingImageBytes = null;
      _detectedObjects.clear();
      _imageData = null; // Clear previous image
      _imageSize = null;
    });

    // --- FIX from last time (to prevent 2nd capture fail) ---
    _buffer.clear();
    // --------------------------------------------------------

    _connection!.output
        .add(Uint8List.fromList(utf8.encode('capture_the_image\n')));
    _connection!.output.allSent.then((_) {
      print('Capture command sent');
    }).catchError((error) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Failed to send command: $error';
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Command error: $error')),
        );
      }
    });
  }

  // --- Helper widget for Status Card ---
  Widget _buildStatusCard() {
    IconData icon;
    Color iconColor;

    if (_isLoading) {
      icon = Icons.hourglass_top_rounded;
      iconColor = Colors.blue;
    } else if (_statusMessage.contains('Disconnected') ||
        _statusMessage.contains('error')) {
      icon = Icons.error_outline_rounded;
      iconColor = Colors.red;
    } else if (_statusMessage.contains('Connected')) {
      icon = Icons.bluetooth_connected_rounded;
      iconColor = Colors.green[700]!;
    } else {
      icon = Icons.info_outline_rounded;
      iconColor = Colors.grey[600]!;
    }

    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: ListTile(
        leading: _isLoading
            ? const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 3),
        )
            : Icon(icon, color: iconColor, size: 30),
        title: const Text('Status', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(_statusMessage, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  // --- Helper widget for Image Display ---
  Widget _buildImageDisplay() {
    // State: Loading (waiting for image)
    if (_isLoading && _imageData == null) {
      return Card(
        elevation: 2.0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
        child: Container(
          height: 250,
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Text(
                'Receiving Image...',
                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    // State: Image is available
    if (_imageData != null && _imageSize != null) {
      final screenSize = MediaQuery.of(context).size;
      return Card(
        elevation: 2.0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
        clipBehavior: Clip.antiAlias, // Clips the image to the card's rounded border
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenSize.width * 0.9,
            maxHeight: screenSize.height * 0.5,
          ),
          child: InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: _imageSize!.width,
                height: _imageSize!.height,
                child: Stack(
                  children: [
                    Image.memory(
                      _imageData!,
                      fit: BoxFit.fill,
                      errorBuilder: (context, error, stackTrace) {
                        print('Image load error: $error');
                        return const Center(
                          child: Text(
                            'Error loading image',
                            style: TextStyle(color: Colors.red),
                          ),
                        );
                      },
                    ),
                    CustomPaint(
                      size: Size(_imageSize!.width, _imageSize!.height),
                      painter: ObjectPainter(_detectedObjects, _imageSize!),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // State: Empty (no image, not loading)
    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Container(
        height: 250,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.photo_camera_back_outlined,
                size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'No Image Captured',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap the capture button to start',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  // --- Helper widget for Results ---
  Widget _buildResultsCard() {
    if (_detectedObjects.isEmpty) {
      return const SizedBox
          .shrink(); // Return an empty widget if no objects
    }

    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Detection Results',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Divider(height: 20),
            // Use ListView.builder for performance if list can be long
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _detectedObjects.length,
              itemBuilder: (context, index) {
                final obj = _detectedObjects[index];
                if (obj.labels.isEmpty) {
                  return const ListTile(
                    leading: Icon(Icons.help_outline),
                    title: Text('Unknown Object'),
                    subtitle: Text('Confidence: N/A'),
                  );
                }
                final label = obj.labels.first; // Show the top label
                final confidence = (label.confidence * 100).toStringAsFixed(1);
                return ListTile(
                  leading: Icon(Icons.label_important_outline, color: Colors.green[700]),
                  title: Text(
                    label.text,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  trailing: Text(
                    '$confidence%',
                    style: TextStyle(
                        color: Colors.grey[600], fontWeight: FontWeight.bold),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // --- This error-handling block is perfect, keep it ---
    if (_user == null ||
        _device == null ||
        _connection == null ||
        !_connection!.isConnected) {
      // This will show a loading indicator while _loadUserData is running
      return Scaffold(
        appBar: AppBar(title: const Text('Smart Recycle Bin')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                _user == null
                    ? 'Logging in...'
                    : 'Connecting to device...',
                style: const TextStyle(fontSize: 16, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // --- Professional UI Build Method ---
    // --- NEW: Added Timer Chip to AppBar actions ---
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          _device!.name ?? 'Smart Recycle Bin',
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.black87),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pushReplacementNamed(
            context,
            '/home',
            arguments: {'user': _user},
          ),
        ),
        actions: [
          // --- NEW: Session Timer Display ---
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Chip(
              avatar: Icon(
                Icons.timer_outlined,
                color: _sessionTimeLeft <= 10
                    ? Colors.red[700]
                    : Colors.green[700],
                size: 18,
              ),
              label: Text(
                '0:${_sessionTimeLeft.toString().padLeft(2, '0')}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _sessionTimeLeft <= 10
                      ? Colors.red[700]
                      : Colors.green[700],
                ),
              ),
              backgroundColor: _sessionTimeLeft <= 10
                  ? Colors.red.withOpacity(0.1)
                  : Colors.green.withOpacity(0.1),
            ),
          ),
          // ----------------------------------
          // Clear image/detection button
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: (_imageData != null || _detectedObjects.isNotEmpty) && !_isLoading
                ? () {
              setState(() {
                _imageData = null;
                _imageSize = null;
                _detectedObjects.clear();
                _statusMessage = 'Cleared. Ready to capture.';
              });
            }
                : null,
            tooltip: 'Clear Image',
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // 1. Status Card
              _buildStatusCard(),
              const SizedBox(height: 16),

              // 2. Image Display Card (or loading/empty state)
              _buildImageDisplay(),
              const SizedBox(height: 16),

              // 3. Results Card (only shows if objects are detected)
              _buildResultsCard(),
              const SizedBox(height: 80), // Space for FAB
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLoading ? null : _captureImage,
        backgroundColor: _isLoading ? Colors.grey : Colors.green,
        icon: _isLoading
            ? const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: Colors.white,
          ),
        )
            : const Icon(Icons.camera_alt),
        label: Text(_isLoading ? 'Capturing...' : 'Capture Image'),
      ),
    );
  }
}

// --- ObjectPainter class (unchanged) ---
class ObjectPainter extends CustomPainter {
  final List<DetectedObject> objects;
  final Size imageSize;

  ObjectPainter(this.objects, this.imageSize);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (final obj in objects) {
      final rect = obj.boundingBox;
      final scaleX = size.width / imageSize.width;
      final scaleY = size.height / imageSize.height;
      final scaledRect = Rect.fromLTRB(
        rect.left * scaleX,
        rect.top * scaleY,
        rect.right * scaleX,
        rect.bottom * scaleY,
      );

      canvas.drawRect(scaledRect, paint);

      if (obj.labels.isNotEmpty) {
        final label = obj.labels.first; // Show top label
        textPainter.text = TextSpan(
          text: ' ${label.text} (${(label.confidence * 100).toStringAsFixed(1)}%) ',
          style: const TextStyle(
            color: Colors.white,
            backgroundColor: Colors.red,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        );
        textPainter.layout();
        // Position text slightly inside the top-left corner
        textPainter.paint(canvas, Offset(scaledRect.left, scaledRect.top));
      }
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => true;
}

