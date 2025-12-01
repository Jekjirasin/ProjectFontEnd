import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';

class Appointmentpage extends StatefulWidget {
  const Appointmentpage({
    super.key,
    this.shopId,
    this.shopName = "ร้าน A",
    this.shopAddress = "บ้านเลขที่ 123 หมู่ 1 ต.ริมกก อ.เมือง จ.เชียงราย",
    this.lat,
    this.lng,
    this.veggies = const [],
    this.dateInspection, // ใช้เป็นวันที่ใน path ของ API ใหม่
  });

  final int? shopId;
  final String shopName;
  final String shopAddress;
  final double? lat;
  final double? lng;
  final List<String> veggies;
  final String? dateInspection; // YYYY-MM-DD ที่มาจากหน้า admin

  @override
  State<Appointmentpage> createState() => _AppointmentpageState();
}

class _AppointmentpageState extends State<Appointmentpage> {
  bool _loading = true;
  String? _error;

  int? _shopId;
  DateTime? _selectedDate;

  // สำหรับแสดง
  List<String> _veggies = [];

  // วันที่ส่งตรวจของ "กลุ่มคำขอ" ที่จะใช้สำหรับนัด (ได้จาก API เส้นใหม่)
  String? _groupDateInspection; // YYYY-MM-DD
  DateTime? _groupDateInspectionDate; // object ไว้เทียบ/โชว์

  // 🔹 ข้อมูลเจ้าของร้านจาก /requests/all
  String? _ownerFullName; // ชื่อ-นามสกุล
  String? _ownerPhone; // เบอร์โทร

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();

      _shopId =
          widget.shopId ??
          (prefs.getInt('shop_id') ??
              int.tryParse(prefs.getString('shop_id') ?? ''));

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id ในเครื่อง';
          _loading = false;
        });
        return;
      }

      // 1) ดึงรายชื่อผัก pending ไว้โชว์
      await _fetchVeggiesByShopId(_shopId!);

      // 1.1) ดึง "ชื่อ-นามสกุลเจ้าของร้าน + เบอร์โทร" จาก /requests/all
      await _fetchOwnerFromAll(_shopId!);

      // รวมกับที่ส่งมาจากหน้าก่อน (กันกรณี API ยังว่าง)
      if (widget.veggies.isNotEmpty) {
        final s = {..._veggies, ...widget.veggies};
        _veggies = s.toList()..sort();
      }

      // 2) ใช้ widget.dateInspection เป็นวันที่ใน path; ถ้าไม่มี -> ใช้ "วันนี้"
      final dateYMD = _pickYmd(widget.dateInspection);

      // 3) ดึงกลุ่มตามวันที่จาก API เส้นใหม่: /requests/grouped-by-date/{shopId}/{date}
      await _fetchGroupDateFor(_shopId!, dateYMD);

      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _error = 'เกิดข้อผิดพลาด: $e';
        _loading = false;
      });
    }
  }

  /// เลือก YYYY-MM-DD จากสตริงที่ส่งมา (ถ้า null/ว่าง ใช้วันนี้)
  String _pickYmd(String? raw) {
    String ymd;
    if (raw != null && raw.trim().isNotEmpty) {
      ymd = _toYmd(raw)!;
    } else {
      final now = DateTime.now();
      ymd =
          "${now.year.toString().padLeft(4, '0')}-"
          "${now.month.toString().padLeft(2, '0')}-"
          "${now.day.toString().padLeft(2, '0')}";
    }
    return ymd;
  }

  /// ดึง "รายชื่อผักที่ยัง pending" เพียงเพื่อแสดงผล (จาก /requests/shop/{id})
  Future<void> _fetchVeggiesByShopId(int id) async {
    final res = await ApiService.dio.get('/requests/shop/$id');

    final List dataList;
    if (res.data is List) {
      dataList = res.data as List;
    } else if (res.data is Map && res.data['data'] is List) {
      dataList = res.data['data'] as List;
    } else {
      dataList = const [];
    }

    final Set<String> vegSet = {};
    for (final e in dataList.whereType<Map>()) {
      final m = e.map((k, v) => MapEntry(k.toString(), v));
      final status = (m['status'] ?? '').toString().toLowerCase();
      if (status == 'pending') {
        final name = (m['vegeName'] ?? m['req_vegename'] ?? '')
            .toString()
            .trim();
        if (name.isNotEmpty) vegSet.add(name);
      }
    }

    _veggies = vegSet.toList()..sort();
  }

  /// ✅ ใหม่: ดึงข้อมูลเจ้าของร้าน + เบอร์โทร จาก GET /requests/all
  /// - เลือกเรคคอร์ดที่ shop.id == shopId
  /// - ถ้าเจอหลายกลุ่มวันที่ จะใช้รายการที่ dateInspection ใหม่สุด
  Future<void> _fetchOwnerFromAll(int shopId) async {
    final res = await ApiService.dio.get('/requests/all');

    final raw = (res.data is Map && res.data['data'] is List)
        ? (res.data['data'] as List)
        : (res.data is List ? res.data as List : const []);

    DateTime? latest;
    String? fullName;
    String? phone;

    for (final g in raw.whereType<Map>()) {
      final dateStr = (g['dateInspection'] ?? g['date'] ?? '').toString();
      final d = DateTime.tryParse(dateStr);
      final reqs = (g['requests'] is List) ? g['requests'] as List : const [];

      for (final r in reqs.whereType<Map>()) {
        final shop = r['shop'] as Map?;
        if (shop == null) continue;
        final id = shop['id'];
        if (id is! int && id is! num) continue;
        if ((id as num).toInt() != shopId) continue;

        // อัปเดตเมื่อยังไม่เคยมีหรือเจอวันที่ใหม่กว่า
        if (latest == null || (d != null && d.isAfter(latest))) {
          latest = d ?? latest;
          final fn = (shop['ownerFname'] ?? '').toString().trim();
          final ln = (shop['ownerLname'] ?? '').toString().trim();
          fullName = [fn, ln].where((s) => s.isNotEmpty).join(' ').trim();
          phone = (shop['phone'] ?? '').toString().trim();
        }
      }
    }

    setState(() {
      _ownerFullName = (fullName != null && fullName.isNotEmpty)
          ? fullName
          : null;
      _ownerPhone = (phone != null && phone.isNotEmpty) ? phone : null;
    });
  }

  /// ✅ เส้นใหม่: GET /requests/grouped-by-date/{shopId}/{dateYMD}
  /// โครงสร้างคาดหวัง: { date: 'YYYY-MM-DD' | dateInspection: 'YYYY-MM-DD', requests: [ ... ] }
  /// - บันทึก _groupDateInspection = วันที่จาก response (fallback เป็น dateYMD ที่ส่งไป)
  Future<void> _fetchGroupDateFor(int shopId, String dateYMD) async {
    final res = await ApiService.dio.get(
      '/requests/grouped-by-date/$shopId/$dateYMD',
    );

    // รองรับ {data:{...}} หรือ {...} ตรง ๆ
    final raw = (res.data is Map && res.data['data'] != null)
        ? res.data['data']
        : res.data;

    final gotDate = (raw['date'] ?? raw['dateInspection'] ?? dateYMD)
        .toString()
        .trim();

    _groupDateInspection = _toYmd(gotDate) ?? dateYMD;
    _groupDateInspectionDate = DateTime.tryParse(_groupDateInspection!);

    // ถ้าหน้านี้ต้องใช้รายการ requests จากกลุ่มเพื่ออย่างอื่น
    // สามารถอ่านได้จาก raw['requests'] (ไม่จำเป็นต้องใช้งานใน UI ตอนนี้)
  }

  /// แปลงสตริงวันที่ให้ได้รูปแบบ YYYY-MM-DD
  String? _toYmd(String s) {
    final t = s.trim();
    final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    if (re.hasMatch(t)) return t;

    if (t.length >= 10 &&
        RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t.substring(0, 10))) {
      return t.substring(0, 10);
    }

    final dt = DateTime.tryParse(t);
    if (dt != null) {
      return '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';
    }
    return null;
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    final url = Uri.parse(
      "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng",
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ไม่สามารถเปิด Google Maps ได้")),
      );
    }
  }

  Future<void> _submit() async {
    if (_selectedDate == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("กรุณาเลือกวันตรวจ")));
    }
    if (_selectedDate == null) return;

    if (_shopId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("ไม่พบ shop_id")));
      return;
    }
    if (_groupDateInspection == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ไม่พบ dateInspection ของกลุ่มคำขอ")),
      );
      return;
    }

    final dateIso =
        "${_selectedDate!.year.toString().padLeft(4, '0')}-"
        "${_selectedDate!.month.toString().padLeft(2, '0')}-"
        "${_selectedDate!.day.toString().padLeft(2, '0')}";

    try {
      await ApiService.dio.put(
        '/requests/appointment-group',
        data: {
          "shopId": _shopId,
          "dateInspection": _groupDateInspection, // กลุ่มจาก API ใหม่
          "appointmentDay": dateIso, // วันที่คุณเลือกในปฏิทิน
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("นัดวันไม่สำเร็จ: $e")));
      return;
    }

    if (!mounted) return;
    final dateStr =
        "${_selectedDate!.day.toString().padLeft(2, '0')}/"
        "${_selectedDate!.month.toString().padLeft(2, '0')}/"
        "${_selectedDate!.year}";
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "กำหนดวันตรวจ: $dateStr เรียบร้อย (กลุ่ม ${_groupDateInspection!})",
        ),
      ),
    );

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7);
    final primary = const Color(0xFF47A7F5);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "นัดวันตรวจ",
          style: TextStyle(fontSize: 24),
        ),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            onPressed: _loading ? null : _bootstrap,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _bootstrap,
                        child: const Text('ลองใหม่'),
                      ),
                    ],
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    // ===== ข้อมูลร้าน =====
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: lightBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF2E7D32), // สีเขียวเข้ม
                          width: 2,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            "ข้อมูลร้านที่ส่งคำขอ",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            "ชื่อร้าน: ${widget.shopName}",
                            style: const TextStyle(fontSize: 18),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "เจ้าของร้าน: ${_ownerFullName ?? '-'}",
                            style: const TextStyle(fontSize: 18),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "ที่อยู่: ${widget.shopAddress}",
                            style: const TextStyle(fontSize: 18),
                          ),

                          // 🔹 เสริม: เจ้าของร้าน + เบอร์โทร (มาจาก /requests/all)
                          GestureDetector(
                            onTap: () {
                              if (_ownerPhone != null &&
                                  _ownerPhone!.isNotEmpty) {
                                Clipboard.setData(
                                  ClipboardData(text: _ownerPhone!),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text("คัดลอกเบอร์โทรแล้ว"),
                                  ),
                                );
                              }
                            },
                            child: Text(
                              "เบอร์โทร: ${_ownerPhone ?? '-'}",
                              style: const TextStyle(
                                fontSize: 18,
                                color: Colors.blueAccent,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),
                          if (widget.lat != null && widget.lng != null)
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _openGoogleMaps(widget.lat!, widget.lng!),
                              icon: const Icon(Icons.map, color: Colors.white),
                              label: const Text(
                                "เปิดแผนที่นำทาง",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 20,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 2,
                              ),
                            )
                          else
                            const Text(
                              "พิกัดแนบ: -",
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.black87,
                              ),
                            ),
                          const SizedBox(height: 10),
                          const Text(
                            "ผักที่ส่งตรวจ:",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (_veggies.isEmpty)
                            const Text(
                              "— ไม่พบผักสถานะรอตรวจ —",
                              style: TextStyle(fontSize: 16),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _veggies
                                  .map(
                                    (v) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.green.shade200,
                                        ),
                                      ),
                                      child: Text(
                                        v,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // ===== เลือกวันตรวจ + แสดง group dateInspection =====
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: lightBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF2E7D32), // สีเขียวเข้ม
                          width: 2,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            "เลือกวันตรวจ",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Text(
                                "กลุ่มคำขอ (dateInspection): ",
                                style: TextStyle(
                                  color: Colors.black54,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                _groupDateInspection ?? "-",
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            "เลือกวันตั้งแต่วันนี้ไปจนถึงภายใน 1 ปี",
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Card(
                            elevation: 1.5,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 6,
                              ),
                              child: Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: Theme.of(context).colorScheme
                                      .copyWith(
                                        primary: primary,
                                        onPrimary: Colors.white,
                                        surface: Colors.white,
                                        onSurface: Colors.black87,
                                      ),
                                  datePickerTheme: const DatePickerThemeData(
                                    backgroundColor: Colors.white,
                                  ),
                                ),
                                child: CalendarDatePicker(
                                  initialDate: DateTime.now(),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 365),
                                  ),
                                  onDateChanged: (d) =>
                                      setState(() => _selectedDate = d),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text(
                                "กำหนดวันตรวจ",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),
                  ],
                ),
              ),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }
}
