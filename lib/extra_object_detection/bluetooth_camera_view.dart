import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_blue_classic/flutter_blue_classic.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'dart:io';

class BluetoothCameraView extends StatefulWidget {
  final BluetoothDevice device;
  final BluetoothConnection connection;

  const BluetoothCameraView({Key? key, required this.device, required this.connection}) : super(key: key);

  @override
  State<BluetoothCameraView> createState() => _BluetoothCameraViewState();
}

class _BluetoothCameraViewState extends State<BluetoothCameraView> {
  Uint8List? _imageData;
  List<DetectedObject> _detectedObjects = [];
  bool _isLoading = false;
  String _statusMessage = 'Connected';
  final List<int> _buffer = [];
  int _expectedImageSize = 0;
  Uint8List? _pendingImageBytes;
  StreamSubscription<Uint8List>? _inputSubscription;
  ObjectDetector? _objectDetector;
  Size? _imageSize;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    _objectDetector = ObjectDetector(
      options: ObjectDetectorOptions(
        mode: DetectionMode.single,
        classifyObjects: true,
        multipleObjects: true,
      ),
    );
    _setupConnection();
  }

  @override
  void dispose() {
    _inputSubscription?.cancel();
    _timeoutTimer?.cancel();
    _objectDetector?.close();
    widget.connection.dispose();
    super.dispose();
  }

  void _setupConnection() {
    if (widget.connection.isConnected) {
      _inputSubscription = widget.connection.input?.listen(
            (Uint8List data) {
          _buffer.addAll(data);
          _processBuffer();
        },
        onDone: () {
          setState(() {
            _statusMessage = 'Disconnected';
            _isLoading = false;
          });
        },
        onError: (error) {
          setState(() {
            _statusMessage = 'Error: $error';
            _isLoading = false;
          });
        },
      );
    } else {
      setState(() {
        _statusMessage = 'Connection lost';
        _isLoading = false;
      });
    }
  }

  void _processBuffer() {
    // Process header
    if (_expectedImageSize == 0) {
      String bufferString = utf8.decode(_buffer, allowMalformed: true);
      if (bufferString.contains('\n')) {
        int newlineIndex = bufferString.indexOf('\n');
        String header = bufferString.substring(0, newlineIndex).trim();

        if (header.startsWith('START_IMG:')) {
          try {
            int size = int.parse(header.split(':')[1]);
            setState(() {
              _expectedImageSize = size;
              _imageData = null;
              _pendingImageBytes = null;
              _statusMessage = 'Receiving $size bytes...';
              _isLoading = true;
            });
            _buffer.removeRange(0, newlineIndex + 1);

            // Start timeout
            _timeoutTimer?.cancel();
            _timeoutTimer = Timer(const Duration(seconds: 5), () {
              setState(() {
                _statusMessage = 'Transfer timed out';
                _isLoading = false;
                _expectedImageSize = 0;
                _buffer.clear();
                _pendingImageBytes = null;
              });
            });
          } catch (e) {
            setState(() {
              _statusMessage = 'Invalid header: $e';
              _isLoading = false;
            });
            _buffer.clear();
          }
        } else if (header == 'CAPTURE_FAIL') {
          setState(() {
            _statusMessage = 'ESP32 failed to capture photo';
            _isLoading = false;
          });
          _buffer.removeRange(0, newlineIndex + 1);
        } else {
          setState(() {
            _statusMessage = 'Unknown header: $header';
          });
          _buffer.removeRange(0, newlineIndex + 1);
        }
      }
      return;
    }

    // Process image data and footer
    if (_expectedImageSize > 0) {
      if (_buffer.length >= _expectedImageSize && _pendingImageBytes == null) {
        _pendingImageBytes = Uint8List.fromList(_buffer.sublist(0, _expectedImageSize));
        _buffer.removeRange(0, _expectedImageSize);
        setState(() {
          _statusMessage = 'Image data received, waiting for footer...';
        });
      }

      String remainingString = utf8.decode(_buffer, allowMalformed: true);
      int endIndex = remainingString.indexOf('END_IMG');
      if (endIndex != -1) {
        if (_pendingImageBytes != null) {
          setState(() {
            _imageData = _pendingImageBytes;
            _pendingImageBytes = null;
            _expectedImageSize = 0;
            _isLoading = false;
            _statusMessage = 'Image Received!';
          });
          _timeoutTimer?.cancel();
          int removeLength = endIndex + 7;
          if (endIndex + 7 < remainingString.length && remainingString[endIndex + 7] == '\n') {
            removeLength += 1;
          }
          _buffer.removeRange(0, removeLength);
          _detectObjects(_imageData!);
        } else {
          setState(() {
            _statusMessage = 'Received footer without image data';
            _isLoading = false;
          });
          _buffer.clear();
        }
      } else {
        setState(() {
          _statusMessage = _pendingImageBytes != null
              ? 'Waiting for footer...'
              : 'Receiving image... (${_buffer.length}/$_expectedImageSize)';
        });
      }
    }
  }

  Future<void> _detectObjects(Uint8List imageBytes) async {
    if (_objectDetector == null) return;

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

      // Write JPEG to a temp file and use fromFilePath
      final tempFile = await File(
        '${Directory.systemTemp.path}/esp32_cam_${DateTime.now().millisecondsSinceEpoch}.jpg',
      ).create(recursive: true);
      await tempFile.writeAsBytes(imageBytes, flush: true);

      final inputImage = InputImage.fromFilePath(tempFile.path);

      final detectedObjects = await _objectDetector!.processImage(inputImage);
      setState(() {
        _detectedObjects = detectedObjects;
        _statusMessage = '${_detectedObjects.length} object(s) detected';
        _isLoading = false;
      });

      // Clean up temp file
      await tempFile.delete();
    } catch (e) {
      setState(() {
        _statusMessage = 'Detection failed: $e';
        print('Detection error: $e');
        _isLoading = false;
      });
    }
  }

  void _captureImage() {
    if (widget.connection.isConnected) {
      setState(() {
        _isLoading = true;
        _statusMessage = 'Requesting photo...';
        _pendingImageBytes = null;
      });
      widget.connection.output.add(Uint8List.fromList(utf8.encode('capture_the_image\n')));
      widget.connection.output.allSent.then((_) {}).catchError((error) {
        setState(() {
          _statusMessage = 'Failed to send command: $error';
          _isLoading = false;
        });
      });
    } else {
      setState(() {
        _statusMessage = 'Not connected to device';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.name ?? 'ESP32-CAM'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _detectedObjects.isNotEmpty
                ? () {
              setState(() {
                _detectedObjects.clear();
                _statusMessage = 'Image Received!';
              });
            }
                : null,
            tooltip: 'Clear Detection',
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_imageData != null && _imageSize != null)
                Container(
                  constraints: BoxConstraints(
                    maxWidth: screenSize.width * 0.9,
                    maxHeight: screenSize.height * 0.6, // Slightly larger for XGA
                  ),
                  margin: const EdgeInsets.all(16),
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
                                return const Text('Error loading image');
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
                )
              else if (!_isLoading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No image received yet', style: TextStyle(fontSize: 18)),
                ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _statusMessage,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ),
              if (_detectedObjects.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Detected Objects:',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                SizedBox(
                  height: 150,
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _detectedObjects.length,
                    itemBuilder: (context, index) {
                      final obj = _detectedObjects[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: obj.labels.map((label) {
                            final confidence = (label.confidence * 100).toStringAsFixed(1);
                            return Text(
                              '${label.text} ($confidence%)',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _isLoading || !widget.connection.isConnected ? null : _captureImage,
                child: _isLoading
                    ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    SizedBox(width: 8),
                    Text('Capturing...')
                  ],
                )
                    : const Text('Capture Image'),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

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

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
    );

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

      double yOffset = scaledRect.top - 20;
      for (final label in obj.labels) {
        textPainter.text = TextSpan(
          text: '${label.text} (${(label.confidence * 100).toStringAsFixed(1)}%)',
          style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold),
        );
        textPainter.layout();
        textPainter.paint(canvas, Offset(scaledRect.left, yOffset));
        yOffset -= 15;
      }
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => true;
}