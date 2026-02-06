import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OSM Location Tracker',
      theme: ThemeData(
        useMaterial3: true,
        primarySwatch: Colors.green,
      ),
      home: const MapScreen(),
    );
  }
}

enum MapType { osm, topo }

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();

  LatLng _currentPosition = const LatLng(16.4419, 102.8289); // ขอนแก่น fallback
  double _accuracy = 0.0;
  bool _isLoading = true;
  String? _errorMessage;
  MapType _mapType = MapType.osm;

  double _currentZoom = 13.0;
  late StreamSubscription<MapEvent> _mapEventSubscription;

  @override
  void initState() {
    super.initState();
    _determinePosition();

    // Listener track zoom (แก้ให้ใช้ .camera.zoom)
    _mapEventSubscription = _mapController.mapEventStream.listen((event) {
      if (event is MapEventMoveEnd || event is MapEventRotateEnd) {
        final newZoom = _mapController.camera.zoom;
        if ((newZoom - _currentZoom).abs() > 0.1) {
          setState(() {
            _currentZoom = newZoom;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _mapEventSubscription.cancel();
    super.dispose();
  }

  Future<void> _determinePosition() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'กรุณาเปิดใช้งานบริการระบุตำแหน่ง';
          _isLoading = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _errorMessage = 'การอนุญาตถูกปฏิเสธ';
            _isLoading = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage = 'สิทธิ์ถูกปฏิเสธถาวร กรุณาเปิดในตั้งค่าแอป';
          _isLoading = false;
        });
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      ).timeout(const Duration(seconds: 10));

      final newPos = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentPosition = newPos;
        _accuracy = position.accuracy.clamp(0.0, 200.0);
        _isLoading = false;
      });

      _mapController.move(_currentPosition, 15.0);
    } catch (e) {
      setState(() {
        _errorMessage = 'ไม่สามารถดึงตำแหน่งได้: $e';
        _isLoading = false;
      });
    }
  }

  void _toggleMapType() {
    setState(() {
      _mapType = _mapType == MapType.osm ? MapType.topo : MapType.osm;
    });
  }

  String get _tileUrlTemplate {
    switch (_mapType) {
      case MapType.osm:
        return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
      case MapType.topo:
        return 'https://a.tile.opentopomap.org/{z}/{x}/{y}.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('OSM Location Tracker'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(_mapType == MapType.osm ? Icons.terrain : Icons.map),
            tooltip: 'สลับแผนที่ (OSM / Topo)',
            onPressed: _toggleMapType,
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentPosition,
              initialZoom: 13.0,
              minZoom: 3.0,
              maxZoom: 18.5,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: _tileUrlTemplate,
                userAgentPackageName: 'com.example.osm_location_tracker',
              ),
              if (_accuracy > 0 && _currentZoom >= 15.0)
                CircleLayer(
                  optimizeRadiusInMeters: true,
                  circles: [
                    CircleMarker(
                      point: _currentPosition,
                      radius: _accuracy,
                      useRadiusInMeter: true,
                      color: Colors.blue.withOpacity(0.15),
                      borderColor: Colors.blue.withOpacity(0.4),
                      borderStrokeWidth: 1.0,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _currentPosition,
                    width: 80,
                    height: 80,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.location_pin,
                      color: Colors.red,
                      size: 50,
                      shadows: [Shadow(blurRadius: 10, color: Colors.black45, offset: Offset(2, 2))],
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (_isLoading)
            Container(
              color: Colors.black.withOpacity(0.4),
              child: const Center(child: CircularProgressIndicator()),
            ),

          if (_errorMessage != null)
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Material(
                    elevation: 4,
                    borderRadius: BorderRadius.circular(12),
                    color: Colors.red[800],
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: Colors.white),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _determinePosition,
        icon: const Icon(Icons.my_location),
        label: const Text('ตำแหน่งปัจจุบัน'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }
}