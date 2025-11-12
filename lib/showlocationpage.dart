import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';

// ✅ หน้าล็อกอิน/ร้าน
import 'loginuserpage.dart';
import 'shoppage.dart';

// (เผื่ออนาคตจะกดดูผลตรวจจากหมุด)
import 'showresultspage.dart';

class ShowLocationPage extends StatefulWidget {
  const ShowLocationPage({super.key});
  @override
  State<ShowLocationPage> createState() => _ShowLocationPageState();
}

class _ShowLocationPageState extends State<ShowLocationPage> {
  // ---------- STATE ----------
  final TextEditingController _searchCtrl = TextEditingController();
  final Completer<GoogleMapController> _mapCtrl =
      Completer<GoogleMapController>();

  // เก็บ “กรุ๊ปร้าน” หลังรวมแล้ว
  final List<_ShopGroup> _allGroups = [];
  List<_ShopGroup> _visibleGroups = [];

  int? _shopId; // ใช้แค่สลับปุ่มโปรไฟล์
  bool _loading = true;

  static const _kInitialCam = CameraPosition(
    target: LatLng(18.7900, 98.9930),
    zoom: 12,
  );

  // ---- PREF KEYS ----
  static const String kRememberMe = 'remember_me';
  static const String kShopId = 'shop_id';
  static const String kAuthToken = 'auth_token';
  static const String kExpiresAt = 'expires_at';

  // helper ปลอดภัย
  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  // ✅ บังคับให้ต้องล็อกอินใหม่ทุกครั้ง (ถ้าไม่ได้ติ๊ก Remember)
  Future<void> _enforceLoginOnLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(kRememberMe) ?? false;
    if (!remember) {
      await prefs.remove(kShopId);
      await prefs.remove(kAuthToken);
      await prefs.remove(kExpiresAt);
    }
  }

  String _query = "";
  Timer? _debounce;

  // ---------- LIFECYCLE ----------
  @override
  void initState() {
    super.initState();
    _enforceLoginOnLaunch().then((_) async {
      await _loadShopId();
      await _fetchFromApi(); // ดึงจาก /results/map-pins/1 แล้ว “กรุ๊ปตาม shopId”
      await _initToUserLocation();
    });

    _searchCtrl.addListener(() {
      if (mounted) setState(() {}); // โชว์/ซ่อนปุ่มล้าง
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ---------- LOCATION ----------
  Future<void> _initToUserLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (!mounted) return;
      if (!_mapCtrl.isCompleted) return;
      final ctrl = await _mapCtrl.future;
      if (!mounted) return;

      if (_visibleGroups.isNotEmpty) {
        await _fitAllMarkers();
      } else {
        await ctrl.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(pos.latitude, pos.longitude), 15),
        );
      }
    } catch (_) {}
  }

  // ---------- PREFS ----------
  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    final remember = prefs.getBool(kRememberMe) ?? false;
    final id = prefs.getInt(kShopId);
    _safeSetState(() {
      _shopId = (remember && id != null && id > 0) ? id : null;
    });
  }

  // ---------- API ----------
  String _joinUrl(String base, String path) {
    final b = base.trim().replaceAll(RegExp(r'/+$'), '');
    final p = path.trim().replaceAll(RegExp(r'^/+'), '');
    return '$b/$p';
  }

  bool _isApproved(dynamic item) {
    final result = (item['result'] ?? '').toString().trim().toLowerCase();
    final status = (item['status'] ?? '').toString().trim().toLowerCase();
    final passed = item['passed'];
    final byResult =
        result.contains('ผ่าน') ||
        result == 'approved' ||
        result == 'pass' ||
        result == 'passed';
    final byStatus =
        status.contains('ผ่าน') ||
        status == 'approved' ||
        status == 'pass' ||
        status == 'passed';
    final byBool = passed == true;
    return byResult || byStatus || byBool;
  }

  /// ดึงหมุดจาก /results/map-pins/1 แล้ว “รวมกลุ่มตาม shopId”
  Future<void> _fetchFromApi() async {
    try {
      _safeSetState(() => _loading = true);
      final dio = Dio();
      final base = (dotenv.env['BACKEND_API_URL'] ?? 'http://10.0.2.2:8081/api')
          .trim();

      // กันกรณี base มี/ไม่มี /api
      final candidates = <String>[
        _joinUrl(base, '/results/map-pins'),
        _joinUrl(base, '/api/results/map-pins'),
      ];

      Response? ok;
      for (final url in candidates) {
        final res = await dio.get(
          url,
          options: Options(validateStatus: (s) => true),
        );
        if (!mounted) return;
        if (res.statusCode == 200 && res.data is List) {
          ok = res;
          break;
        }
      }
      if (ok == null) {
        _safeSetState(() => _loading = false);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('โหลดข้อมูลไม่สำเร็จ (404) กรุณาตรวจ URL / .env'),
          ),
        );
        return;
      }

      // แปลงเป็น "จุดดิบ"
      final List<_ShopPin> pins = [];
      for (final item in (ok.data as List)) {
        // if (!_isApproved(item)) continue;

        final name = (item['shopName'] ?? '').toString().trim();
        final loc = (item['location'] ?? '').toString().trim();
        if (name.isEmpty || loc.isEmpty) continue;

        final parts = loc.split(',');
        if (parts.length != 2) continue;

        final lat = double.tryParse(parts[0].trim());
        final lng = double.tryParse(parts[1].trim());
        if (lat == null || lng == null) continue;

        final sidRaw = item['shopId'];
        final int? sid = (sidRaw is int)
            ? sidRaw
            : int.tryParse((sidRaw ?? '').toString());
        if (sid == null)
          continue; // ถ้าไม่มี shopId ข้าม ไม่งั้นจะไปรวมเป็นร้านเดียว

        // ⬇️ เก็บฟิลด์เสริม ถ้ามีใน payload
        final vegeName = (item['vegeName'] ?? '').toString().trim();
        final resultText = (item['result'] ?? 'ผ่านการตรวจสอบ')
            .toString()
            .trim();
        final testedDate = (item['testedDate'] ?? '')
            .toString()
            .trim(); // เช่น 2025-10-30
        final certificateUrl = (item['certificateUrl'] ?? '').toString().trim();
        final certificateImageUrl = (item['certificateImageUrl'] ?? '')
            .toString()
            .trim();

        pins.add(
          _ShopPin(
            shopId: sid,
            name: name,
            pos: LatLng(lat, lng),
            vegeName: vegeName.isEmpty ? null : vegeName,
            resultText: resultText.isEmpty ? null : resultText,
            testedDate: testedDate.isEmpty ? null : testedDate,
            certificateUrl: certificateUrl.isEmpty ? null : certificateUrl,
            certificateImageUrl: certificateImageUrl.isEmpty
                ? null
                : certificateImageUrl,
            locationText: '$lat,$lng',
          ),
        );
      }

      // 🔴 รวมกลุ่มตาม shopId → คำนวณ centroid + count + representative fields
      final groups = _groupPinsByShop(pins);

      _safeSetState(() {
        _allGroups
          ..clear()
          ..addAll(groups);
        _visibleGroups = List.from(groups);
        _loading = false;
      });

      await _fitAllMarkers();
    } catch (e) {
      if (!mounted) return;
      _safeSetState(() => _loading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เชื่อมต่อ API ไม่ได้: $e')));
    }
  }

  // รวมกลุ่มตาม shopId แล้วคำนวณ centroid + เลือก representative fields
  List<_ShopGroup> _groupPinsByShop(List<_ShopPin> pins) {
    final Map<int, List<_ShopPin>> byShop = {};
    for (final p in pins) {
      byShop.putIfAbsent(p.shopId, () => []).add(p);
    }

    final List<_ShopGroup> out = [];
    byShop.forEach((shopId, list) {
      // ชื่อร้าน: เอาชื่อที่เจอบ่อยที่สุด หรือชื่อแรก
      final name =
          _mostFrequentName(list) ??
          (list.isNotEmpty ? list.first.name : 'ร้าน $shopId');

      // centroid
      double sumLat = 0, sumLng = 0;
      for (final p in list) {
        sumLat += p.pos.latitude;
        sumLng += p.pos.longitude;
      }
      final centroid = LatLng(sumLat / list.length, sumLng / list.length);

      // representative fields: ใช้อันแรกที่ไม่ว่าง
      String? firstNonEmptyString(String? Function(_ShopPin p) pick) {
        for (final p in list) {
          final v = pick(p);
          if (v != null && v.trim().isNotEmpty) return v.trim();
        }
        return null;
      }

      out.add(
        _ShopGroup(
          shopId: shopId,
          name: name,
          pos: centroid,
          count: list.length,
          points: list.map((e) => e.pos).toList(),
          vegeName: firstNonEmptyString((p) => p.vegeName),
          resultText:
              firstNonEmptyString((p) => p.resultText) ?? 'ผ่านการตรวจสอบ',
          testedDate: firstNonEmptyString((p) => p.testedDate),
          certificateUrl: firstNonEmptyString((p) => p.certificateUrl),
          certificateImageUrl: firstNonEmptyString(
            (p) => p.certificateImageUrl,
          ),
          locationText: '${centroid.latitude},${centroid.longitude}',
        ),
      );
    });

    // sort ตามชื่อร้าน
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  String? _mostFrequentName(List<_ShopPin> list) {
    if (list.isEmpty) return null;
    final map = <String, int>{};
    for (final p in list) {
      map[p.name] = (map[p.name] ?? 0) + 1;
    }
    String? best;
    int bestCnt = -1;
    map.forEach((k, v) {
      if (v > bestCnt) {
        best = k;
        bestCnt = v;
      }
    });
    return best;
  }

  // ---------- NAV HELPERS ----------
  Future<void> _openResultPage(_ShopGroup g) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Showresultspage(shopId: g.shopId, shopName: g.name),
      ),
    );
  }

  Future<void> _openGoogleMaps(LatLng target) async {
    final url = Uri.parse(
      "https://www.google.com/maps/dir/?api=1&destination=${target.latitude},${target.longitude}",
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _applyFilterAndZoom({bool animateToFirstIfSingle = true}) async {
    final q = _query.trim().toLowerCase();

    _safeSetState(() {
      _visibleGroups = _allGroups
          .where(
            (g) => g.name.toLowerCase().contains(q) || g.shopId.toString() == q,
          )
          .toList();
    });

    if (!_mapCtrl.isCompleted) return;
    final ctrl = await _mapCtrl.future;
    if (!mounted) return;

    if (_visibleGroups.isEmpty) {
      await ctrl.animateCamera(CameraUpdate.newCameraPosition(_kInitialCam));
      return;
    }

    if (_visibleGroups.length == 1 && animateToFirstIfSingle) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleGroups.first.pos, 15),
      );
    } else {
      await _fitAllMarkers();
    }
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      _query = text;
      await _applyFilterAndZoom(animateToFirstIfSingle: false);
    });
  }

  Future<void> _onSearchSubmitted(String text) async {
    _debounce?.cancel();
    _query = text;
    await _applyFilterAndZoom(animateToFirstIfSingle: true);
  }

  Future<void> _clearSearch() async {
    _debounce?.cancel();
    _searchCtrl.clear();
    _query = "";
    await _applyFilterAndZoom(animateToFirstIfSingle: false);
  }

  Set<Marker> get _markers {
    return _visibleGroups.map((g) {
      return Marker(
        markerId: MarkerId(
          'shop_${g.shopId}_${g.pos.latitude}_${g.pos.longitude}',
        ),
        position: g.pos,
        infoWindow: InfoWindow(
          title: '${g.name}',
          snippet: 'แตะเพื่อดูผลตรวจ',
          onTap: () => _openResultPage(g),
        ),
      );
    }).toSet();
  }

  Future<void> _fitAllMarkers() async {
    if (_visibleGroups.isEmpty) return;
    if (!_mapCtrl.isCompleted) return;
    final ctrl = await _mapCtrl.future;
    if (!mounted) return;

    if (_visibleGroups.length == 1) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleGroups.first.pos, 15),
      );
      return;
    }

    try {
      final bounds = _computeBounds(
        _visibleGroups.map((e) => e.pos).toList(),
        pad: 0.001,
      );
      final cameraUpdate = CameraUpdate.newLatLngBounds(bounds, 80);
      await ctrl.animateCamera(cameraUpdate);
    } catch (_) {
      await ctrl.animateCamera(
        CameraUpdate.newLatLngZoom(_visibleGroups.first.pos, 15),
      );
    }
  }

  LatLngBounds _computeBounds(List<LatLng> points, {double pad = 0}) {
    double south = points.first.latitude;
    double north = points.first.latitude;
    double west = points.first.longitude;
    double east = points.first.longitude;

    for (final p in points.skip(1)) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }

    if ((north - south).abs() < 1e-9) {
      north += pad;
      south -= pad;
    }
    if ((east - west).abs() < 1e-9) {
      east += pad;
      west -= pad;
    }

    return LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final loginButton = OutlinedButton(
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Colors.black, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        backgroundColor: Colors.white,
      ),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Loginuserpage()),
        );
        if (!mounted) return;
        await _loadShopId(); // อัปเดตสถานะ UI เท่านั้น
        await _fetchFromApi(); // รีเฟรชหมุด
      },
      child: const Text(
        "เข้าสู่ระบบ",
        style: TextStyle(color: Colors.black, fontSize: 16),
      ),
    );

    final profileIcon = IconButton(
      tooltip: 'ร้านของฉัน',
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const Shoppage()),
        );
        if (!mounted) return;
        await _loadShopId();
        await _fetchFromApi();
      },
      icon: const Icon(Icons.person, color: Colors.black),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          "ร้านค้าผักปลอดสารพิษ",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        actions: [
          // IconButton(
          //   tooltip: 'รีเฟรช',
          //   onPressed: _fetchFromApi,
          //   icon: const Icon(Icons.refresh, color: Colors.black),
          // ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: (_shopId != null && _shopId! > 0)
                  ? profileIcon
                  : loginButton,
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Material(
              elevation: 2,
              borderRadius: BorderRadius.circular(30),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: "ค้นหา: ชื่อร้าน",
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: (_searchCtrl.text.isNotEmpty)
                      ? IconButton(
                          tooltip: 'ล้าง',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.cancel_rounded),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                ),
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: _onSearchSubmitted,
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition: _kInitialCam,
                  mapType: MapType.normal,
                  markers: _markers,
                  myLocationEnabled: true,
                  myLocationButtonEnabled: true,
                  zoomControlsEnabled: false,
                  onMapCreated: (c) async {
                    if (!_mapCtrl.isCompleted) _mapCtrl.complete(c);
                    await Future.delayed(const Duration(milliseconds: 300));
                    if (!mounted) return;
                    await _fitAllMarkers();
                  },
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: FloatingActionButton.extended(
                    heroTag: "fit_all",
                    onPressed: () async {
                      if (_visibleGroups.isEmpty) {
                        if (!_mapCtrl.isCompleted) return;
                        final ctrl = await _mapCtrl.future;
                        await ctrl.animateCamera(
                          CameraUpdate.newCameraPosition(_kInitialCam),
                        );
                      } else {
                        await _fitAllMarkers();
                      }
                    },
                    label: const Text("ดูหมุดทั้งหมด"),
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 5)],
              ),
              child: (_visibleGroups.isEmpty)
                  ? const _EmptyResult()
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      itemCount: _visibleGroups.length,
                      separatorBuilder: (_, __) => const Divider(height: 16),
                      itemBuilder: (context, index) {
                        final g = _visibleGroups[index];
                        return Row(
                          children: [
                            const Icon(
                              Icons.verified,
                              color: Colors.green,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${g.name}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () =>
                                  _openGoogleMaps(g.pos), // ⬅️ นำทางอย่างเดียว
                              icon: const Icon(
                                Icons.directions,
                                color: Colors.white,
                              ),
                              label: const Text(
                                "นำทาง",
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
      backgroundColor: const Color(0xFFEFEFEF),
    );
  }
}

// ---------- MODELS ----------
class _ShopPin {
  final int shopId;
  final String name;
  final LatLng pos;

  // ⬇️ ข้อมูลเสริมสำหรับโชว์ผลตรวจ
  final String? vegeName;
  final String? resultText;
  final String? testedDate;
  final String? certificateUrl;
  final String? certificateImageUrl;
  final String? locationText;

  const _ShopPin({
    required this.shopId,
    required this.name,
    required this.pos,
    this.vegeName,
    this.resultText,
    this.testedDate,
    this.certificateUrl,
    this.certificateImageUrl,
    this.locationText,
  });
}

class _ShopGroup {
  final int shopId;
  final String name;
  final LatLng pos; // centroid ของทุกพิกัดในร้าน
  final int count; // จำนวนพิกัดทั้งหมดของร้าน
  final List<LatLng> points;

  // ⬇️ ตัวแทนข้อมูลสำหรับโชว์หน้า Showresultspage
  final String? vegeName;
  final String? resultText;
  final String? testedDate;
  final String? certificateUrl;
  final String? certificateImageUrl;
  final String? locationText;

  const _ShopGroup({
    required this.shopId,
    required this.name,
    required this.pos,
    required this.count,
    required this.points,
    this.vegeName,
    this.resultText,
    this.testedDate,
    this.certificateUrl,
    this.certificateImageUrl,
    this.locationText,
  });
}

class _EmptyResult extends StatelessWidget {
  const _EmptyResult();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off_rounded, size: 42, color: Colors.black45),
            SizedBox(height: 12),
            Text(
              "ไม่พบร้านที่ตรงกับคำค้นหา",
              style: TextStyle(fontSize: 16, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
