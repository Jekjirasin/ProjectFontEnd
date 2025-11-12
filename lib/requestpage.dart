import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart'; // ✅ ใช้ LatLng
import 'selectlocationpage.dart'; // ✅ หน้าเลือกตำแหน่งบนแผนที่
import 'package:dio/dio.dart'; // ✅ จัดการ HTTP และจับสถานะ

// ===== โมเดลร้าน =====
class Shop {
  final int id;
  final String shopName;
  final String? ownerFname;
  final String? ownerLname;
  final String? houseNumber;
  final String? moo;
  final String? street;
  final String? tumbon;
  final String? amper;
  final String? province;
  final String? phone;

  Shop({
    required this.id,
    required this.shopName,
    this.ownerFname,
    this.ownerLname,
    this.houseNumber,
    this.moo,
    this.street,
    this.tumbon,
    this.amper,
    this.province,
    this.phone,
  });

  factory Shop.fromMap(Map<String, dynamic> json) {
    String? _s(v) => v == null ? null : v.toString();
    return Shop(
      id: (json['id'] ?? json['shop_id']) is int
          ? (json['id'] ?? json['shop_id'])
          : int.tryParse((json['id'] ?? json['shop_id']).toString()) ?? 0,
      shopName: _s(json['shopName'] ?? json['shop_name'] ?? '') ?? '',
      ownerFname: _s(
        json['ownerFname'] ?? json['shop_ownerfname'] ?? json['owner_fname'],
      ),
      ownerLname: _s(
        json['ownerLname'] ?? json['shop_ownerlname'] ?? json['owner_lname'],
      ),
      houseNumber: _s(
        json['houseNumber'] ?? json['shop_housenumber'] ?? json['house_no'],
      ),
      moo: _s(json['moo'] ?? json['shop_moo']),
      street: _s(json['street'] ?? json['shop_street'] ?? json['road']),
      tumbon: _s(json['tumbon'] ?? json['tambon'] ?? json['subdistrict']),
      amper: _s(
        json['amper'] ?? json['amphoe'] ?? json['amphur'] ?? json['district'],
      ),
      province: _s(json['province'] ?? json['shop_province']),
      phone: _s(json['phone'] ?? json['shop_phone'] ?? json['tel']),
    );
  }
}

class Requestpage extends StatefulWidget {
  const Requestpage({super.key, this.shopId, this.initialShop});

  final int? shopId;
  final Shop? initialShop;

  @override
  State<Requestpage> createState() => _RequestpageState();
}

class _RequestpageState extends State<Requestpage> {
  final _formKey = GlobalKey<FormState>();

  int? _shopId;
  Shop? _shop;
  bool _loadingShop = true;
  String? _shopError;

  final List<TextEditingController> _veggieCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];

  final TextEditingController _latCtrl = TextEditingController();
  final TextEditingController _lngCtrl = TextEditingController();

  double? _lat;
  double? _lng;

  bool _submitting = false;
  // ใส่ในคลาส _RequestpageState (เช่น ใต้ _pickOnMap())
  void _addVeggieField() {
    setState(() => _veggieCtrls.add(TextEditingController()));
  }

  // แนะนำใส่ด้วย เพื่อป้องกัน memory leak
  @override
  void dispose() {
    for (final c in _veggieCtrls) {
      c.dispose();
    }
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() => _loadingShop = true);

    if (widget.shopId != null) _shopId = widget.shopId;
    if (widget.initialShop != null) _shop = widget.initialShop;

    if (_shopId == null) {
      final prefs = await SharedPreferences.getInstance();
      _shopId =
          prefs.getInt('shop_id') ??
          int.tryParse(prefs.getString('shop_id') ?? '');
    }

    if (_shop == null && _shopId != null && _shopId! > 0) {
      await _fetchShopById(_shopId!);
    }

    setState(() => _loadingShop = false);
  }

  Future<void> _fetchShopById(int id) async {
    try {
      final res = await ApiService.dio.get('/shops/$id');
      final d = res.data;
      Map<String, dynamic> data;
      if (d is Map<String, dynamic>) {
        if (d['data'] is Map<String, dynamic>) {
          data = d['data'];
        } else if (d['shop'] is Map<String, dynamic>) {
          data = d['shop'];
        } else {
          data = d;
        }
      } else {
        data = {};
      }

      final shop = Shop.fromMap(data);
      setState(() {
        _shop = shop;
        _shopError = null;
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('shop_name', shop.shopName);
      await prefs.setString('shop_address', _buildAddress(shop));
    } catch (e) {
      setState(() => _shopError = 'โหลดข้อมูลร้านไม่สำเร็จ: $e');
    }
  }

  String _buildAddress(Shop? s) {
    if (s == null) return "-";
    String _orEmpty(String? v) => v?.trim() ?? "";
    final hn = _orEmpty(s.houseNumber);
    final moo = _orEmpty(s.moo);
    final street = _orEmpty(s.street);
    final tumbon = _orEmpty(s.tumbon);
    final amper = _orEmpty(s.amper);
    final province = _orEmpty(s.province);

    final line1 = [
      if (hn.isNotEmpty) "บ้านเลขที่ $hn",
      if (moo.isNotEmpty) "หมู่ $moo",
      if (street.isNotEmpty) street,
    ].join(" ");

    final line2 = [
      if (tumbon.isNotEmpty) "ตำบล $tumbon",
      if (amper.isNotEmpty) "อำเภอ $amper",
      if (province.isNotEmpty) "จังหวัด $province",
    ].join(" ");

    final address = [line1, line2].where((e) => e.trim().isNotEmpty).join("\n");
    return address.isNotEmpty ? address : "-";
  }

  String? _validateRequiredNumber(String? v, {required String label}) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return "กรุณากรอก$label";
    final numRegex = RegExp(r'^-?\d+(\.\d+)?$');
    if (!numRegex.hasMatch(value)) return "$label ต้องเป็นตัวเลขเท่านั้น";
    final n = double.tryParse(value);
    if (n == null) return "$label ไม่ถูกต้อง";
    if (label.contains("ละติจูด") && (n < -90 || n > 90))
      return "ละติจูดต้องอยู่ระหว่าง -90 ถึง 90";
    if (label.contains("ลองจิจูด") && (n < -180 || n > 180))
      return "ลองจิจูดต้องอยู่ระหว่าง -180 ถึง 180";
    return null;
  }

  final List<TextInputFormatter> _numFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[-0-9.]')),
  ];

  Future<void> _attachCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('กรุณาเปิด Location Service')),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('ไม่ได้รับสิทธิ์ตำแหน่ง')));
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      _lat = pos.latitude;
      _lng = pos.longitude;

      _latCtrl.text = _lat!.toStringAsFixed(6);
      _lngCtrl.text = _lng!.toStringAsFixed(6);

      await Clipboard.setData(
        ClipboardData(text: '${_latCtrl.text},${_lngCtrl.text}'),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'แนบตำแหน่งแล้ว: ${_latCtrl.text}, ${_lngCtrl.text} (คัดลอกแล้ว)',
          ),
        ),
      );
      setState(() {});
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เกิดข้อผิดพลาด: $e')));
    }
  }

  // ✅ เปิดหน้าแผนที่ให้เลือกละติจูด/ลองจิจูด แล้วนำมาใส่ฟอร์ม
  Future<void> _pickOnMap() async {
    final initLat = double.tryParse(_latCtrl.text.trim());
    final initLng = double.tryParse(_lngCtrl.text.trim());

    final LatLng? picked = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SelectLocationPage(
          initialLat: (initLat != null && initLng != null) ? initLat : null,
          initialLng: (initLat != null && initLng != null) ? initLng : null,
        ),
      ),
    );

    if (picked != null) {
      _lat = picked.latitude;
      _lng = picked.longitude;
      _latCtrl.text = _lat!.toStringAsFixed(6);
      _lngCtrl.text = _lng!.toStringAsFixed(6);

      await Clipboard.setData(
        ClipboardData(text: '${_latCtrl.text},${_lngCtrl.text}'),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'เลือกรับพิกัด: ${_latCtrl.text}, ${_lngCtrl.text} (คัดลอกแล้ว)',
          ),
        ),
      );
      setState(() {});
    }
  }

  // ====== 🔎 ตรวจพิกัดซ้ำกับร้านอื่นก่อนส่ง ======
  Future<bool> _precheckLocation({
    required int shopId,
    required double lat,
    required double lng,
  }) async {
    final q = {
      'shopId': shopId,
      'lat': double.parse(lat.toStringAsFixed(6)),
      'lng': double.parse(lng.toStringAsFixed(6)),
    };

    // ⚠️ ป้องกัน /api ซ้ำหรือขาด: ถ้า baseUrl มี /api อยู่แล้ว ให้ใช้ '/location/check'
    final base = ApiService.dio.options.baseUrl;
    final bool baseHasApi =
        RegExp(r'(^|/)api/?$').hasMatch(base) || base.contains('/api/');
    final String path = baseHasApi
    ? '/requests/location-check'
    : '/api/requests/location-check';

    debugPrint(
      'CHECK URL => $base$path?shopId=${q['shopId']}&lat=${q['lat']}&lng=${q['lng']}',
    );

    try {
      final r = await ApiService.dio.get(path, queryParameters: q);
      return r.data is Map && r.data['ok'] == true;
    } on DioException catch (e) {
      // ✅ ดัก 404 และ 409 ให้ขึ้นแจ้งเตือนผู้ใช้
      String msg;
      if (e.response?.statusCode == 404) {
        msg =
            '❌ ไม่พบเซิร์ฟเวอร์ตรวจพิกัด (หมุดไม่ถูกต้อง หรือ API ยังไม่เปิดใช้)';
      } else if (e.response?.statusCode == 409) {
        msg = (e.response?.data is Map && e.response?.data['message'] != null)
            ? e.response!.data['message'].toString()
            : '❌ พิกัดนี้ถูกใช้โดยร้านอื่นแล้ว';
      } else {
        msg = '⚠️ ตรวจสอบพิกัดไม่สำเร็จ (${e.message})';
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
        );
      }
      return false;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('⚠️ เกิดข้อผิดพลาดในการตรวจพิกัด: $e')),
        );
      }
      return false;
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;

    if (_shopId == null || _shopId! <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ไม่พบ shop_id กรุณาเข้าสู่ระบบ')),
      );
      return;
    }

    final veggies = _veggieCtrls
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (veggies.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณากรอกชื่อผักอย่างน้อย 1 รายการ')),
      );
      return;
    }

    final lat = double.parse(_latCtrl.text.trim());
    final lng = double.parse(_lngCtrl.text.trim());

    // 🔎 เช็คก่อนส่ง
    final canUse = await _precheckLocation(
      shopId: _shopId!,
      lat: lat,
      lng: lng,
    );
    if (!canUse) return;

    final shopLocation = '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
    final String dateInspection = DateTime.now()
        .toIso8601String()
        .split('T')
        .first;

    setState(() => _submitting = true);

    int submitted = 0;
    final List<String> failed = [];
    bool willPop = false;

    try {
      for (final name in veggies) {
        final payload = {
          "shop": {"id": _shopId},
          "vegeName": name,
          "shopLocation": shopLocation,
          "dateInspection": dateInspection,
        };

        try {
          final res = await ApiService.dio.post(
            '/requests/create',
            data: payload,
          );
          debugPrint('POST /requests/create [$name] => ${res.statusCode}');
          submitted++;
        } catch (e) {
          debugPrint('POST /requests/create FAILED [$name] => $e');
          failed.add(name);
        }
      }

      if (!mounted) return;

      final ok = submitted;
      final fail = failed.length;
      final msg = fail == 0
          ? 'ส่งคำขอสำเร็จ $ok รายการ'
          : 'ส่งสำเร็จ $ok รายการ • ล้มเหลว $fail รายการ: ${failed.join(", ")}';

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

      // ✅ ถ้ามีอย่างน้อย 1 รายการส่งสำเร็จ → กลับไป Shoppage พร้อมสั่งให้รีเฟรช
      if (ok > 0) {
        willPop = true;
        await Future.delayed(
          const Duration(milliseconds: 300),
        ); // ให้ SnackBar โชว์สั้น ๆ
        if (mounted) Navigator.pop(context, true); // Shoppage จะ refresh เอง
      }
    } finally {
      if (!willPop && mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Widget _sectionHeader(IconData icon, String title, {String? subtitle}) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Icon(icon, size: 22, color: Colors.green.shade700),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _sectionCard({required Widget child}) => Card(
    elevation: 2,
    margin: const EdgeInsets.symmetric(vertical: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final lightBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "ส่งคำขอตรวจrequestpage.dart",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        foregroundColor: Colors.black87,
      ),
      body: Form(
        key: _formKey,
        child: SafeArea(
          child: _loadingShop
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ===== ข้อมูลร้าน =====
                      _sectionCard(
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: lightBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                _shop?.shopName ?? "ร้านของฉัน",
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _buildAddress(_shop),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                (_shop?.phone?.trim().isNotEmpty ?? false)
                                    ? _shop!.phone!
                                    : "-",
                                style: const TextStyle(fontSize: 16),
                              ),
                              if (_shopError != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  _shopError!,
                                  style: const TextStyle(color: Colors.red),
                                ),
                                const SizedBox(height: 6),
                                OutlinedButton(
                                  onPressed: _loadingShop
                                      ? null
                                      : () async {
                                          setState(() => _loadingShop = true);
                                          await _fetchShopById(_shopId!);
                                          if (mounted)
                                            setState(
                                              () => _loadingShop = false,
                                            );
                                        },
                                  child: const Text("ลองใหม่"),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // ===== รายการผัก =====
                      _sectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _sectionHeader(
                              Icons.spa_outlined,
                              "รายการผักที่ต้องการตรวจ",
                              subtitle: "กรอกอย่างน้อย 1 รายการ",
                            ),
                            const SizedBox(height: 12),
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _veggieCtrls.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _veggieCtrls[i],
                                        decoration: InputDecoration(
                                          labelText: "ชื่อผัก #${i + 1}",
                                          hintText: i == 0
                                              ? "เช่น คะน้า"
                                              : null,
                                          border: const OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        validator: (v) {
                                          if (i == 0) {
                                            final anyFilled = _veggieCtrls.any(
                                              (c) => c.text.trim().isNotEmpty,
                                            );
                                            return anyFilled
                                                ? null
                                                : "กรอกอย่างน้อย 1 รายการ";
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (_veggieCtrls.length > 1)
                                      IconButton(
                                        tooltip: "ลบช่องนี้",
                                        onPressed: () {
                                          setState(() {
                                            _veggieCtrls.removeAt(i).dispose();
                                          });
                                        },
                                        icon: const Icon(Icons.delete_outline),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: _addVeggieField,
                                icon: const Icon(Icons.add),
                                label: const Text("เพิ่มรายการ"),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ===== ตำแหน่งร้าน =====
                      _sectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _sectionHeader(
                              Icons.my_location_outlined,
                              "ตำแหน่งร้าน",
                              subtitle:
                                  "เลือกตำแหน่งบนแผนที่หรือใช้ GPS ปัจจุบัน จากนั้นตรวจสอบ/แก้ไขตัวเลขได้",
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _latCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          signed: true,
                                          decimal: true,
                                        ),
                                    inputFormatters: _numFormatters,
                                    decoration: const InputDecoration(
                                      labelText: "ละติจูด (Latitude)",
                                      hintText: "เช่น 19.685705",
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    validator: (v) => _validateRequiredNumber(
                                      v,
                                      label: "ละติจูด",
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _lngCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          signed: true,
                                          decimal: true,
                                        ),
                                    inputFormatters: _numFormatters,
                                    decoration: const InputDecoration(
                                      labelText: "ลองจิจูด (Longitude)",
                                      hintText: "เช่น 99.746149",
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    validator: (v) => _validateRequiredNumber(
                                      v,
                                      label: "ลองจิจูด",
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // ✅ ปุ่มเลือกตำแหน่ง + ปุ่มใช้ GPS
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _pickOnMap,
                                    icon: const Icon(Icons.place),
                                    label: const Text("เลือกตำแหน่งบนแผนที่"),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green.shade700,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _attachCurrentLocation,
                                    icon: const Icon(Icons.gps_fixed),
                                    label: const Text("แนบตำแหน่ง (GPS)"),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      side: BorderSide(
                                        color: Colors.green.shade700,
                                      ),
                                      foregroundColor: Colors.green.shade800,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            if (_lat != null && _lng != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                "พิกัดล่าสุด: ${_lat!.toStringAsFixed(6)}, ${_lng!.toStringAsFixed(6)}",
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 100),
                    ],
                  ),
                ),
        ),
      ),

      // ===== Sticky Submit Button =====
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + bottomPad * 0),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 8,
                offset: Offset(0, -2),
              ),
            ],
          ),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: const Icon(Icons.send),
              label: Text(_submitting ? "กำลังส่ง..." : "ส่งคำขอ"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF47A7F5),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
