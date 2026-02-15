// import 'dart:typed_data';
// import 'dart:convert';
// import 'package:flutter/material.dart';
// import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
//
// class BluetoothCameraView extends StatefulWidget {
//   // ... (find and pass the BluetoothDevice address)
//   final BluetoothDevice server;
//
//   const BluetoothCameraView({Key? key, required this.server}) : super(key: key);
//
//   @override
//   State<BluetoothCameraView> createState() => _BluetoothCameraViewState();
// }
//
// class _BluetoothCameraViewState extends State<BluetoothCameraView> {
//   BluetoothConnection? connection;
//   Uint8List? _imageData;
//   bool _isLoading = false;
//   String _statusMessage = "Not Connected";
//
//   // Buffer to hold incoming data
//   final List<int> _buffer = [];
//   int _expectedImageSize = 0;
//
//   @override
//   void initState() {
//     super.initState();
//     _connect();
//   }
//
//   @override
//   void dispose() {
//     connection?.dispose();
//     super.dispose();
//   }
//
//   void _connect() {
//     BluetoothConnection.toAddress(widget.server.address).then((connection) {
//       setState(() {
//         _statusMessage = "Connected!";
//       });
//       connection = connection;
//
//       // --- Listen for incoming data ---
//       connection.input!.listen((Uint8List data) {
//         _buffer.addAll(data); // Add new data to our buffer
//         _processBuffer(); // Try to process the buffer
//
//       }, onDone: () {
//         setState(() { _statusMessage = "Disconnected"; });
//       });
//
//     }).catchError((error) {
//       setState(() { _statusMessage = "Connection Failed: $error"; });
//     });
//   }
//
//   // --- This is the complex part: processing the byte stream ---
//   void _processBuffer() {
//     if (_expectedImageSize == 0) {
//       // We are waiting for a header
//       String bufferString = utf8.decode(_buffer, allowMalformed: true);
//
//       if (bufferString.contains("\n")) {
//         // We have at least one full line
//         String header = bufferString.substring(0, bufferString.indexOf("\n")).trim();
//
//         if (header.startsWith("START_IMG:")) {
//           int size = int.parse(header.split(":")[1]);
//           setState(() {
//             _expectedImageSize = size;
//             _imageData = null; // Clear old image
//             _statusMessage = "Receiving $size bytes...";
//             _isLoading = true;
//           });
//
//           // Remove the header from the buffer
//           _buffer.removeRange(0, bufferString.indexOf("\n") + 1);
//         } else if (header == "CAPTURE_FAIL") {
//           setState(() { _statusMessage = "ESP32 failed to capture photo"; });
//           _buffer.removeRange(0, bufferString.indexOf("\n") + 1);
//         } else {
//           // Unknown data, just clear it
//           _buffer.removeRange(0, bufferString.indexOf("\n") + 1);
//         }
//       }
//     }
//
//     // We are waiting for image data
//     if (_expectedImageSize > 0 && _buffer.length >= _expectedImageSize) {
//       // We have enough data for the image
//       Uint8List imageBytes = Uint8List.fromList(
//           _buffer.sublist(0, _expectedImageSize)
//       );
//
//       // Remove image data from buffer
//       _buffer.removeRange(0, _expectedImageSize);
//
//       // Now, look for the "END_IMG" footer
//       String remainingString = utf8.decode(_buffer, allowMalformed: true);
//       if(remainingString.contains("END_IMG")) {
//         // Success!
//         setState(() {
//           _imageData = imageBytes;
//           _expectedImageSize = 0;
//           _isLoading = false;
//           _statusMessage = "Image Received!";
//         });
//         // Clear the footer from the buffer
//         _buffer.removeRange(0, remainingString.indexOf("\n") + 1);
//       } else {
//         // This is bad, data is out of sync.
//         // For a real app, you need much better error handling.
//       }
//     }
//   }
//
//
//   void _getPhoto() {
//     if (connection?.isConnected ?? false) {
//       setState(() {
//         _isLoading = true;
//         _statusMessage = "Requesting photo...";
//       });
//       // Send the command string (with newline)
//       connection!.output.add(Uint8List.fromList(utf8.encode("check_the_photo\n")));
//       connection!.output.allSent;
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     // ... Build your UI with a button that calls _getPhoto()
//     // and an Image.memory(_imageData) to display the photo.
//     // (See the previous answer's build method for an example)
//     return Scaffold(
//       appBar: AppBar(title: Text(widget.server.name ?? "ESP32-CAM")),
//       body: Center(
//           child: Column(
//             children: [
//               // ... Your Image display widget ...
//               if (_imageData != null) Image.memory(_imageData!),
//               Text(_statusMessage),
//               ElevatedButton(
//                   onPressed: _isLoading ? null : _getPhoto,
//                   child: const Text("Check the Photo")
//               )
//             ],
//           )
//       ),
//     );
//   }
// }