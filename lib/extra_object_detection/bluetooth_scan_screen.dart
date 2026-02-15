// import 'package:flutter/material.dart';
// import 'package:flutter_blue_classic/flutter_blue_classic.dart';
//
// class BluetoothScanScreen extends StatefulWidget {
//   const BluetoothScanScreen({super.key});
//
//   @override
//   State<BluetoothScanScreen> createState() => _BluetoothScanScreenState();
// }
//
// class _BluetoothScanScreenState extends State<BluetoothScanScreen> {
//   final FlutterBlueClassic _flutterBlue = FlutterBlueClassic.instance;
//   List<BluetoothDevice> _devices = [];
//   bool _isScanning = false;
//
//   Future<void> _startScan() async {
//     setState(() {
//       _isScanning = true;
//       _devices.clear();
//     });
//     final scanResults = await _flutterBlue.scan(timeout: const Duration(seconds: 5));
//     setState(() {
//       _devices = scanResults.where((d) => d.name.contains('ESP32')).toList(); // Filter for ESP32
//       _isScanning = false;
//     });
//   }
//
//   Future<void> _connectToDevice(BluetoothDevice device) async {
//     final connection = await device.connect();
//     if (connection.isConnected) {
//       Navigator.pushNamed(
//         context,
//         '/bin_usage',
//         arguments: {'device': device, 'connection': connection},
//       );
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Connection failed')));
//     }
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(title: const Text('Scan for Smart Recycle Bin')),
//       body: Column(
//         children: [
//           ElevatedButton(
//             onPressed: _isScanning ? null : _startScan,
//             child: Text(_isScanning ? 'Scanning...' : 'Start Scan'),
//           ),
//           Expanded(
//             child: ListView.builder(
//               itemCount: _devices.length,
//               itemBuilder: (context, index) {
//                 final device = _devices[index];
//                 return ListTile(
//                   title: Text(device.name ?? 'Unknown'),
//                   subtitle: Text(device.address),
//                   onTap: () => _connectToDevice(device),
//                 );
//               },
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }