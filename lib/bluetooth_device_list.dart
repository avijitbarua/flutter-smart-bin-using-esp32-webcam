import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_classic/flutter_blue_classic.dart';

class BluetoothDeviceList extends StatefulWidget {
  const BluetoothDeviceList({Key? key}) : super(key: key);

  @override
  State<BluetoothDeviceList> createState() => _BluetoothDeviceListState();
}

class _BluetoothDeviceListState extends State<BluetoothDeviceList> {
  final _flutterBlueClassic = FlutterBlueClassic();
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  final Set<BluetoothDevice> _scanResults = {};
  StreamSubscription<BluetoothDevice>? _scanSubscription;
  bool _isScanning = false;
  StreamSubscription<bool>? _scanningStateSubscription;
  int? _connectingToIndex;

  @override
  void initState() {
    super.initState();
    _initPlatformState();
    _startScan(); // Automatically start scanning on init
  }

  Future<void> _initPlatformState() async {
    try {
      _adapterState = await _flutterBlueClassic.adapterStateNow;
      _adapterStateSubscription =
          _flutterBlueClassic.adapterState.listen((current) {
            if (mounted) setState(() => _adapterState = current);
          });
      _scanSubscription = _flutterBlueClassic.scanResults.listen((device) {
        if (mounted && (device.name?.contains('Smart Recycle Bin') ?? false)) {
          // Only add devices that match
          setState(() => _scanResults.add(device));
        }
      });
      _scanningStateSubscription =
          _flutterBlueClassic.isScanning.listen((isScanning) {
            if (mounted) setState(() => _isScanning = isScanning);
          });
    } catch (e) {
      print('Error initializing platform state: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Bluetooth init error: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  void dispose() {
    _adapterStateSubscription?.cancel();
    _scanSubscription?.cancel();
    _scanningStateSubscription?.cancel();
    _flutterBlueClassic.stopScan();
    super.dispose();
  }

  Future<void> _startScan() async {
    if (_isScanning) {
      _flutterBlueClassic.stopScan();
    } else {
      // Clear results only when starting a new scan
      setState(() {
        _scanResults.clear();
        _isScanning = true;
      });
      try {
        _flutterBlueClassic.startScan();
      } catch (e) {
        print('Scan error: $e');
        setState(() => _isScanning = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Scan error: $e')),
          );
        }
      }
    }
  }

  Future<void> _connectToDevice(BluetoothDevice device, int index) async {
    setState(() => _connectingToIndex = index);
    // Stop scanning before connecting
    if (_isScanning) {
      _flutterBlueClassic.stopScan();
    }

    try {
      final connection = await _flutterBlueClassic.connect(device.address);
      if (!mounted) return;
      if (connection != null && connection.isConnected) {
        setState(() => _connectingToIndex = null);
        Navigator.pushReplacementNamed(
          context,
          '/bin_usage',
          // Note: We navigate away, so no need to pass 'user' from here
          // 'bin_usage' will load it, just like 'home_screen' does.
          arguments: {'device': device, 'connection': connection},
        );
      } else {
        throw Exception('Connection failed');
      }
    } catch (e) {
      setState(() => _connectingToIndex = null);
      print('Connection error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tap again to connect')),
        );
      }
    }
  }

  // --- NEW: Helper widget for the adapter state card ---
  Widget _buildAdapterStateCard() {
    bool isBtOn = _adapterState == BluetoothAdapterState.on;
    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      margin: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 8.0),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
        leading: Icon(
          isBtOn ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
          color: isBtOn ? Colors.green[700] : Colors.red,
          size: 30,
        ),
        title: const Text('Bluetooth Adapter',
            style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(isBtOn ? 'Adapter is ON' : 'Adapter is OFF'),
        trailing: Text(
          _adapterState.toString().split('.').last.toUpperCase(),
          style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isBtOn ? Colors.green[700] : Colors.black54),
        ),
        onTap: () async {
          if (!isBtOn) {
            try {
              _flutterBlueClassic.turnOn();
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed to enable Bluetooth: $e')),
                );
              }
            }
          }
        },
      ),
    );
  }

  // --- NEW: Helper widget for the device list card ---
  Widget _buildDeviceCard(BluetoothDevice device, int index) {
    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      margin: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        onTap: _connectingToIndex == null // Disable tap while connecting
            ? () => _connectToDevice(device, index)
            : null,
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(Icons.developer_board,
                    size: 28.0, color: Colors.green[700]),
              ),
              const SizedBox(width: 16),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name ?? 'Unknown Device',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      device.address,
                      style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Trailing info or loader
              _connectingToIndex == index
                  ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
                  : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${device.rssi ?? 'N/A'} dBm',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    device.bondState.toString().split('.').last,
                    style:
                    TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- NEW: Helper widget to build the list view or states ---
  Widget _buildDeviceList() {
    List<BluetoothDevice> scanResults = _scanResults.toList();

    if (_isScanning && scanResults.isEmpty) {
      // State: Scanning...
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'Scanning for Smart Recycle Bins...',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    if (scanResults.isEmpty) {
      // State: No devices found
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text(
              'No Smart Recycle Bins found.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap "Start Scan" to search again.',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    // State: Devices found
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 16.0),
      itemCount: scanResults.length,
      itemBuilder: (context, index) {
        return _buildDeviceCard(scanResults[index], index);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'Connect to Smart Recycle Bin',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: Column(
        children: [
          // 1. Adapter State
          _buildAdapterStateCard(),

          // 2. "Available Devices" Title
          Padding(
            padding: const EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Available Devices',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (_isScanning)
                  const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
              ],
            ),
          ),

          // 3. Device List or Status
          Expanded(
            child: _buildDeviceList(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startScan,
        label: Text(_isScanning ? 'Stop Scan' : 'Start Scan'),
        icon: Icon(_isScanning ? Icons.stop : Icons.bluetooth_searching),
        backgroundColor: _isScanning ? Colors.red : Colors.green,
      ),
    );
  }
}