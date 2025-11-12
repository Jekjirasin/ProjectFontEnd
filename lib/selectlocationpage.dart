import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

class SelectLocationPage extends StatefulWidget {
  const SelectLocationPage({
    super.key,
    this.initialLat,
    this.initialLng,
  });

  final double? initialLat;
  final double? initialLng;

  @override
  State<SelectLocationPage> createState() => _SelectLocationPageState();
}

class _SelectLocationPageState extends State<SelectLocationPage> {
  final Completer<GoogleMapController> _mapCtrl = Completer<GoogleMapController>();
  LatLng? _picked; // ตำแหน่งที่ผู้ใช้แตะเลือก
  LatLng _fallback = const LatLng(18.7883, 98.9853); // ค่าเริ่มต้น (เชียงใหม่ตัวเมืองโดยประมาณ)

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    // 1) ถ้ามีค่าเริ่มต้นจากหน้าก่อน → ใช้เลย
    if (widget.initialLat != null && widget.initialLng != null) {
      _fallback = LatLng(widget.initialLat!, widget.initialLng!);
      setState(() {});
      return;
    }

    // 2) ลองระบุตำแหน่งปัจจุบันเพื่อเลื่อนกล้อง (ถ้าอนุญาต)
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) return;

      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      _fallback = LatLng(pos.latitude, pos.longitude);
      setState(() {});
    } catch (_) {
      // ถ้าไม่ได้สิทธิ์/ผิดพลาด → ใช้ _fallback เดิม
    }
  }

  Future<void> _confirmPick() async {
    if (_picked == null) return;
    Navigator.pop(context, _picked); // ส่ง LatLng กลับ
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      if (_picked != null)
        Marker(
          markerId: const MarkerId('picked'),
          position: _picked!,
          draggable: true,
          onDragEnd: (p) => setState(() => _picked = p),
        ),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text("เลือกตำแหน่งบนแผนที่"),
        centerTitle: true,
        actions: [
          // TextButton(
          //   onPressed: _picked == null ? null : _confirmPick,
          //   child: const Text("ใช้ตำแหน่งนี้", style: TextStyle(color: Colors.white)),
          // ),
        ],
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
      ),
      body: GoogleMap(
        initialCameraPosition: CameraPosition(target: _fallback, zoom: 14),
        onMapCreated: (c) => _mapCtrl.complete(c),
        onTap: (latLng) => setState(() => _picked = latLng),
        markers: markers,
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        compassEnabled: true,
        mapToolbarEnabled: true,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          color: Colors.white,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_picked == null)
                const Text("แตะบนแผนที่เพื่อวางหมุดตำแหน่ง",
                    style: TextStyle(color: Colors.black54))
              else
                Column(
                  children: [
                    Text(
                      "ละติจูด: ${_picked!.latitude.toStringAsFixed(6)}   "
                      "ลองจิจูด: ${_picked!.longitude.toStringAsFixed(6)}",
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _confirmPick,
                        icon: const Icon(Icons.check),
                        label: const Text("ใช้ตำแหน่งนี้"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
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
}
