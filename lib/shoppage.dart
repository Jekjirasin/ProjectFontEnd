import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'showlocationpage.dart';
import 'requestpage.dart';
import 'certificatepage.dart'; // เผื่อใช้
import 'shopeditpage.dart';

/// ===== helper: หัวข้อหนา + เส้นยาว =====
class _TitleWithLine extends StatelessWidget {
  final String text;
  const _TitleWithLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Divider(height: 1, thickness: 1, color: Color(0xFFE0E0E0)),
        ),
      ],
    );
  }
}

/// ===== helper: Chip แสดงสถานะ (มีสี) =====
class _StatusChip extends StatelessWidget {
  final String text; // "รอตรวจ" / "ผ่าน" / "ไม่ผ่าน"
  final Color bg;
  final Color fg;
  const _StatusChip({
    super.key,
    required this.text,
    required this.bg,
    required this.fg,
  });

  factory _StatusChip.pending() => const _StatusChip(
    text: 'รอตรวจ',
    bg: Color(0xFFFFF3CD),
    fg: Color(0xFF856404),
  );

  factory _StatusChip.approved() => const _StatusChip(
    text: 'ผ่าน',
    bg: Color(0xFFD4EDDA),
    fg: Color(0xFF155724),
  );

  factory _StatusChip.rejected() => const _StatusChip(
    text: 'ไม่ผ่าน',
    bg: Color(0xFFF8D7DA),
    fg: Color(0xFF721C24),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withOpacity(.25)),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// ===== helper: เส้นคั่น item (ระยะเหมือนในรูป) =====
class _ItemDivider extends StatelessWidget {
  const _ItemDivider({super.key});
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Divider(height: 1, thickness: 1, color: Color(0xFFDDDDDD)),
    );
  }
}

class Shoppage extends StatefulWidget {
  const Shoppage({super.key});

  @override
  State<Shoppage> createState() => _ShoppageState();
}

/// การ์ด Section: พื้นขาว ขอบเขียว มุมโค้ง + เงา (เหมือนภาพตัวอย่าง)
class _SectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  const _SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white, // พื้นขาว
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF4CAF50), // เขียวโทนเดียวกับ header
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000), // เงาอ่อนๆ
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
    );
  }
}

class _ShoppageState extends State<Shoppage> {
  int? _shopId;

  Shop? _shop;
  bool _loading = true; // โหลด shop_id ครั้งแรก
  bool _fetching = false; // กำลังเรียก API
  String? _error;

  // กลุ่มคำขอ แยกตาม "วันที่ส่งตรวจ"
  List<RequestGroup> _groups = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadShopId();
    if (_shopId != null && _shopId! > 0) {
      await Future.wait([_fetchShop(), _fetchGroupedFromApi()]);
    }
  }

  Future<void> _openCertificate(int resultId) async {
    final baseUri = Uri.parse(ApiService.dio.options.baseUrl);
    final uri = baseUri.resolve('api/results/$resultId/certificate');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _loadShopId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt('shop_id');
    setState(() {
      _shopId = id;
      _loading = false;
    });
  }

  Map<String, dynamic> _asStringKeyMap(Object? obj) {
    if (obj is Map) return obj.map((k, v) => MapEntry(k.toString(), v));
    return <String, dynamic>{};
  }

  Future<void> _fetchShop() async {
    if (_shopId == null || _shopId! <= 0) return;
    setState(() {
      _fetching = true;
      _error = null;
    });

    try {
      final res = await ApiService.dio.get('/shops/$_shopId');
      final data = res.data;

      Map<String, dynamic> shopMap = {};
      if (data is Map) {
        final root = _asStringKeyMap(data);
        if (root['data'] is Map) {
          shopMap = _asStringKeyMap(root['data']);
        } else if (root['shop'] is Map) {
          shopMap = _asStringKeyMap(root['shop']);
        } else {
          shopMap = root;
        }
      }

      if (shopMap.isEmpty) {
        setState(() => _error = 'รูปแบบข้อมูลร้านไม่ถูกต้อง');
      } else {
        setState(() => _shop = Shop.fromMap(shopMap));
      }
    } catch (e) {
      setState(() => _error = 'โหลดข้อมูลร้านไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// ดึงรายชื่อผักจาก /requests/grouped-by-date/{shop_id}
  Future<void> _fetchGroupedFromApi() async {
    if (_shopId == null || _shopId! <= 0) return;

    setState(() {
      _fetching = true;
      _error = null;
    });

    try {
      debugPrint(
        'GET ${ApiService.dio.options.baseUrl}requests/grouped-by-date/$_shopId',
      );
      final res = await ApiService.dio.get(
        '/requests/grouped-by-date/${_shopId}',
      );
      final groups = _parseGroupsFromGroupedApi(
        res.data,
        filterShopId: _shopId,
      );
      _applyGroupsSorted(groups);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        try {
          debugPrint(
            'GET ${ApiService.dio.options.baseUrl}requests/all (fallback)',
          );
          final res2 = await ApiService.dio.get('/requests/all');
          final groups2 = _parseGroupsFromGroupedApi(
            res2.data,
            filterShopId: _shopId,
          );
          _applyGroupsSorted(groups2);
        } catch (e2) {
          setState(() => _error = 'โหลดรายการผักไม่สำเร็จ (fallback): $e2');
        }
      } else {
        setState(() => _error = 'โหลดรายการผักไม่สำเร็จ: ${e.message}');
      }
    } catch (e) {
      setState(() => _error = 'โหลดรายการผักไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  /// แปลงข้อมูล:
  /// [
  ///   {
  ///     "dateInspection": "YYYY-MM-DD",
  ///     "requests": [{ id, shop:{...}, vegeName/req_vegename, appointmentDay/req_appointmentday, status/req_status, resuId, ... }]
  ///   }
  /// ]
  List<RequestGroup> _parseGroupsFromGroupedApi(
    dynamic data, {
    int? filterShopId,
  }) {
    final List<RequestGroup> out = [];

    if (data is! List) return out;

    for (final e in data.whereType<Map>()) {
      final m = _asStringKeyMap(e);
      final dateKey = (m['dateInspection'] ?? '').toString().trim();

      final reqs = (m['requests'] is List) ? (m['requests'] as List) : const [];
      final items = <RequestItem>[];

      for (final r in reqs.whereType<Map>()) {
        final rm = _asStringKeyMap(r);

        int? sid;
        if (rm['shop'] is Map) {
          final shopMap = _asStringKeyMap(rm['shop']);
          final rawId = shopMap['id'] ?? shopMap['shop_id'];
          sid = (rawId is int) ? rawId : int.tryParse('$rawId');
        }
        sid ??= (rm['shop_id'] is int)
            ? rm['shop_id'] as int
            : int.tryParse('${rm['shop_id']}');

        if (filterShopId != null && sid != filterShopId) {
          continue; // ข้ามร้านอื่น
        }

        String st = (rm['status'] ?? rm['req_status'] ?? 'pending')
            .toString()
            .toLowerCase()
            .trim();

        if (st == 'passed' || st == 'success' || st == 'done') {
          st = 'approved';
        } else if (st == 'reject' ||
            st == 'rejected' ||
            st == 'fail' ||
            st == 'failed' ||
            st == 'denied') {
          st = 'rejected';
        } else if (st != 'pending' && st != 'approved' && st != 'rejected') {
          st = 'pending';
        }

        items.add(
          RequestItem(
            id: (rm['id'] is int)
                ? rm['id'] as int
                : (int.tryParse('${rm['id']}') ?? 0), // = req_id
            resultId: (rm['resuId'] is int)
                ? rm['resuId'] as int
                : int.tryParse('${rm['resuId']}'), // ✅ resu_id
            shopId: sid,
            vegeName: (rm['vegeName'] ?? rm['req_vegename'] ?? '')
                .toString()
                .trim(),
            status: st,
            appointmentDay:
                (rm['appointmentDay']?.toString().isNotEmpty == true)
                ? rm['appointmentDay'].toString()
                : (rm['req_appointmentday']?.toString().isNotEmpty == true
                      ? rm['req_appointmentday'].toString()
                      : null),
            dateInspection:
                (rm['dateInspection'] ?? rm['req_dateinspection'] ?? dateKey)
                    .toString(),
          ),
        );
      }

      if (items.isEmpty) continue;

      final pending = items.where((x) => x.status == 'pending').toList();
      final approved = items.where((x) => x.status == 'approved').toList();
      final rejected = items.where((x) => x.status == 'rejected').toList();

      out.add(
        RequestGroup(
          dateKey,
          pending: pending,
          approved: approved,
          rejected: rejected,
        ),
      );
    }

    return out;
  }

  void _applyGroupsSorted(List<RequestGroup> groups) {
    groups.sort((a, b) {
      final da = a.dateAsDate;
      final db = b.dateAsDate;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da); // ใหม่ก่อน-เก่าทีหลัง
    });
    setState(() => _groups = groups);
  }

  Future<void> _refreshAll() async {
    await Future.wait([_fetchShop(), _fetchGroupedFromApi()]);
  }

  /// กด "ส่งตรวจอีกครั้ง" บนรายการที่ไม่ผ่าน
  Future<void> _onReRequest(RequestItem item) async {
    final bool? refreshed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const Requestpage()),
    );

    if (refreshed == true && mounted) {
      await _refreshAll();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ส่งคำขอตรวจใหม่สำหรับ "${item.vegeName.isEmpty ? "ไม่ระบุชื่อผัก" : item.vegeName}" แล้ว',
          ),
        ),
      );
    }
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    final lightBg = const Color(0xFFDCEED7); // #DCEED7

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_shopId == null || _shopId! <= 0) {
      return Scaffold(
        appBar: AppBar(
          title: const Text(
            "ข้อมูลร้านค้าของฉัน",
            style: TextStyle(fontSize: 24),
          ),
          backgroundColor: const Color.fromARGB(255, 104, 224, 108),
          centerTitle: true,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "ไม่พบ shop_id กรุณาเข้าสู่ระบบใหม่",
                  style: TextStyle(fontSize: 18, color: Colors.red),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      '/loginuserpage',
                      (route) => false,
                    );
                  },
                  child: const Text("ไปหน้าเข้าสู่ระบบ"),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return WillPopScope(
      onWillPop: () async {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/showlocation',
          (route) => false,
        );
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            "ข้อมูลร้านค้าของฉัน",
            style: TextStyle(fontSize: 24),
          ),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'ออกจากระบบ',
              icon: const Icon(Icons.logout),
              onPressed: _confirmLogout,
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refreshAll,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // การ์ดข้อมูลร้าน
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF2E7D32), // ✅ กรอบเขียวเข้ม
                      width: 2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.store, color: Color(0xFF2E7D32)),
                          const SizedBox(width: 6),
                          Text(
                            _shop?.shopName ?? "ร้านของฉัน",
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.person,
                            color: Colors.black54,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'เจ้าของร้าน: ${[_shop?.ownerFname ?? '', _shop?.ownerLname ?? ''].where((e) => e.isNotEmpty).join(' ')}',
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on,
                            color: Colors.black54,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _buildAddress(_shop),
                              style: const TextStyle(fontSize: 15, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.phone,
                            color: Colors.black54,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () async {
                              final phone = _shop?.phone?.trim();
                              if (phone != null && phone.isNotEmpty) {
                                await launchUrl(Uri.parse('tel:$phone'));
                              }
                            },
                            child: Text(
                              _shop?.phone ?? "-",
                              style: const TextStyle(
                                color: Colors.blue,
                                fontSize: 16,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          const Spacer(),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit, size: 18),
                            label: const Text("แก้ไขข้อมูล"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.black87,
                              side: const BorderSide(
                                color: Color(0xFF2E7D32),
                              ), // ขอบเขียวเข้ม
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () async {
                              // ถ้า Shopeditpage ไม่มีพารามิเตอร์ ใช้แบบนี้ได้เลย
                              final bool? refreshed =
                                  await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const Shopeditpage(),
                                    ),
                                  );

                              if (refreshed == true && mounted) {
                                await _fetchShop(); // โหลดข้อมูลร้านใหม่หลังจากแก้ไข
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // ปุ่มส่งคำขอตรวจ
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final bool? refreshed = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => const Requestpage()),
                      );

                      if (refreshed == true && mounted) {
                        await _refreshAll();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('รีเฟรชข้อมูลล่าสุดแล้ว'),
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: const Color(0xFF47A7F5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      "ส่งคำขอตรวจ",
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // SECTION: แสดง “กลุ่มตามวันที่ส่งตรวจ”
                ..._buildGroupedSections(context),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        backgroundColor: const Color(0xFFF5F5F5),
      ),
    );
  }

  List<Widget> _buildGroupedSections(BuildContext context) {
    final lightBg = const Color(0xFFE7F5E7); // เขียวอ่อนสดใส
    if (_groups.isEmpty) {
      return [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: lightBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text("— ยังไม่มีคำขอที่ส่งเข้ามา —"),
        ),
      ];
    }

    // item เรียบง่าย: ซ้ายชื่อผัก / ขวาเป็นสถานะหรือปุ่ม
    Widget _plainItem({required String text, required Widget right}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8), // ← เพิ่มระยะห่างตรงนี้
        child: Row(
          children: [
            const Icon(Icons.eco, color: Colors.black54, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            right,
          ],
        ),
      );
    }

    return _groups.map((g) {
      final appt = _pickAppointmentDay(g);
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: lightBg, // ✅ สีพื้น (เปลี่ยนเป็นอ่อนตามที่ชอบ)
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(
              0xFF2E7D32,
            ), // ✅ สีขอบเขียวเข้มเหมือนกรอบข้อมูลร้าน
            width: 1.5,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000), // ✅ เงาเบาๆ ให้ดูมีมิติ
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // หัวข้อ Section: "วันที่ส่งตรวจ"
            Row(
              children: [
                const Icon(Icons.today, color: Colors.black54, size: 20),
                const SizedBox(width: 8),
                Text(
                  "วันที่ส่งตรวจ: ${g.displayDate}",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ---------- ผักที่รอตรวจ ----------
            const _TitleWithLine("ผักที่รอตรวจ"),
            const SizedBox(height: 8),
            if (g.pending.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: [
                  for (final item in g.pending)
                    _plainItem(
                      text: (item.vegeName.trim().isEmpty)
                          ? '— ไม่ระบุชื่อผัก —'
                          : item.vegeName,
                      right: _StatusChip.pending(),
                    ),
                ],
              ),

            const SizedBox(height: 12),

            // วันนัดตรวจ (รวมของกลุ่ม)
            Row(
              children: [
                const Text(
                  "วันนัดตรวจ",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(appt),
              ],
            ),

            const SizedBox(height: 12),

            // ---------- ผักที่ตรวจผ่าน ----------
            const _TitleWithLine("ผักที่ตรวจผ่าน"),
            const SizedBox(height: 8),
            if (g.approved.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: [
                  for (final item in g.approved)
                    _plainItem(
                      text: (item.vegeName.trim().isEmpty)
                          ? '— ไม่ระบุชื่อผัก —'
                          : item.vegeName,
                      right: ElevatedButton.icon(
                        onPressed: (item.resultId == null || item.resultId == 0)
                            ? null
                            : () => _openCertificate(item.resultId!),
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('ใบรับรอง'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF4CAF50),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                ],
              ),

            const SizedBox(height: 12),

            // ---------- ผักที่ไม่ผ่าน ----------
            const _TitleWithLine("ผักที่ไม่ผ่าน"),
            const SizedBox(height: 8),
            if (g.rejected.isEmpty)
              const Text("— ไม่มี —", style: TextStyle(fontSize: 16))
            else
              Column(
                children: [
                  for (final item in g.rejected)
                    _plainItem(
                      text: (item.vegeName.trim().isEmpty)
                          ? '— ไม่ระบุชื่อผัก —'
                          : item.vegeName,
                      right: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _StatusChip.rejected(),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => _onReRequest(item),
                            icon: const Icon(Icons.refresh),
                            label: const Text("ส่งตรวจอีกครั้ง"),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.black,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Colors.grey),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      );
    }).toList();
  }

  /// คืนค่าวันนัดตรวจของกลุ่ม (ถ้าไม่มี ➜ 'ยังไม่ได้นัดวัน')
  String _pickAppointmentDay(RequestGroup g) {
    final src = g.pending.isNotEmpty
        ? g.pending
        : (g.approved.isNotEmpty ? g.approved : g.rejected);
    if (src.isEmpty) return 'ยังไม่ได้นัดวัน';
    final iso = src.first.appointmentDay;
    return _fmtAppt(iso);
  }

  // ---------- formatter เสริม ----------
  String _fmtAppt(String? iso) {
    if (iso == null || iso.trim().isEmpty) return 'ยังไม่ได้นัดวัน';
    final parts = iso.split('-'); // คาดว่า YYYY-MM-DD
    if (parts.length == 3) {
      final y = parts[0];
      final m = parts[1].padLeft(2, '0');
      final d = parts[2].padLeft(2, '0');
      return '$d/$m/$y';
    }
    return 'ยังไม่ได้นัดวัน';
  }

  String _fmtDateYmd(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '-';
    final parts = iso.split('-'); // YYYY-MM-DD
    if (parts.length == 3) {
      final y = parts[0];
      final m = parts[1].padLeft(2, '0');
      final d = parts[2].padLeft(2, '0');
      return '$d/$m/$y';
    }
    return iso;
  }

  Future<void> _confirmLogout() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('ยืนยันการออกจากระบบ'),
          content: const Text('คุณต้องการออกจากระบบใช่หรือไม่?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('ยืนยัน'),
            ),
          ],
        );
      },
    );

    if (ok == true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('shop_id');
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ShowLocationPage()),
        (route) => false,
      );
    }
  }

  String _buildAddress(Shop? s) {
    if (s == null) return "-";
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

  String _orEmpty(String? v) => v?.trim() ?? "";
}

//// ===== Models =====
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
    int _int(v) => (v is int) ? v : int.tryParse('$v') ?? 0;

    return Shop(
      id: _int(json['id'] ?? json['shop_id']),
      shopName: (json['shopName'] ?? json['shop_name'] ?? '').toString(),
      ownerFname: (json['ownerFname'] ?? json['shop_ownerfname'])?.toString(),
      ownerLname: (json['ownerLname'] ?? json['shop_ownerlname'])?.toString(),
      houseNumber: (json['houseNumber'] ?? json['shop_housenumber'])
          ?.toString(),
      moo: (json['moo'] ?? json['shop_moo'])?.toString(),
      street: (json['street'] ?? json['shop_street'])?.toString(),
      tumbon: (json['tumbon'] ?? json['shop_tumbon'])?.toString(),
      amper: (json['amper'] ?? json['shop_amper'])?.toString(),
      province: (json['province'] ?? json['shop_province'])?.toString(),
      phone: (json['phone'] ?? json['shop_phone'])?.toString(),
    );
  }
}

class RequestItem {
  final int id; // req_id
  final int? resultId; // ✅ resu_id ใช้เปิดใบรับรอง
  final int? shopId;
  final String vegeName;
  final String status;
  final String? appointmentDay;
  final String? dateInspection;

  RequestItem({
    required this.id,
    this.resultId,
    required this.vegeName,
    required this.status,
    this.shopId,
    this.appointmentDay,
    this.dateInspection,
  });
}

class RequestGroup {
  final String? dateRaw; // คาดรูป YYYY-MM-DD
  final List<RequestItem> pending;
  final List<RequestItem> approved;
  final List<RequestItem> rejected;

  RequestGroup(
    this.dateRaw, {
    this.pending = const [],
    this.approved = const [],
    this.rejected = const [],
  });

  DateTime? get dateAsDate {
    if (dateRaw == null || dateRaw!.trim().isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dateRaw!);
    if (m != null) {
      final y = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      final d = int.tryParse(m.group(3)!);
      if (y != null && mo != null && d != null) {
        return DateTime.tryParse(
          '$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
        );
      }
    }
    return null;
  }

  String get displayDate {
    final dt = dateAsDate;
    if (dt == null) return 'ไม่ระบุวัน';
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    return '$d/$m/$y';
  }
}
