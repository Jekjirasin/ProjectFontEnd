import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart'; // ใช้เปิด Google Maps
import 'package:flutter/services.dart'; // สำหรับ Clipboard

class Reportpage extends StatefulWidget {
  const Reportpage({
    super.key,
    this.shopId, // ส่งจากหน้า Admin ได้ (ถ้าไม่ส่งจะอ่านจาก prefs)
    this.dateInspection, // YYYY-MM-DD (ถ้าไม่ส่งจะอ่านจาก prefs)
    this.shopLocation, // พิกัด "lat,lng" ถ้ามี
  });

  final int? shopId;
  final String? dateInspection;
  final String? shopLocation;

  @override
  State<Reportpage> createState() => _ReportpageState();
}

class _ReportpageState extends State<Reportpage> {
  bool _loading = true;
  String? _error;

  int? _shopId;
  Shop? _shop;

  // วันที่กรอง (YYYY-MM-DD)
  String? _filterDateYmd;

  List<InspectRequest> _requests = [];

  // เก็บสถานะของแต่ละ request id -> status
  final Map<int, String> _statusByRequest = {};

  // ไฟล์แนบ (UI อย่างเดียว)
  PlatformFile? _pickedFile;
  String? _pickedFileName;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  // ===== util: เลือก location จากหลายคีย์ (และ lat,lng) =====
  String? _pickLocation(Map obj) {
    String _s(dynamic v) => (v?.toString() ?? '').trim();

    final loc = _s(obj['location']).isNotEmpty
        ? _s(obj['location'])
        : _s(obj['req_location']).isNotEmpty
        ? _s(obj['req_location'])
        : _s(obj['requestLocation']).isNotEmpty
        ? _s(obj['requestLocation'])
        : '';

    if (loc.isNotEmpty) return loc;

    final lat = _s(obj['lat']).isNotEmpty
        ? _s(obj['lat'])
        : _s(obj['latitude']);
    final lng = _s(obj['lng']).isNotEmpty
        ? _s(obj['lng'])
        : _s(obj['longitude']);
    if (lat.isNotEmpty && lng.isNotEmpty) return '$lat,$lng';

    return null;
  }

  // แปลงเป็น YYYY-MM-DD ถ้าเป็นรูปแบบอื่น
  String? _toYmd(String? s) {
    final t = (s ?? '').trim();
    if (t.isEmpty) return null;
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

  bool _sameYmd(String? a, String? b) {
    final aa = _toYmd(a);
    final bb = _toYmd(b);
    if (aa == null || bb == null) return false;
    return aa == bb;
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1) shopId
      _shopId =
          widget.shopId ??
          prefs.getInt('shop_id') ??
          int.tryParse(prefs.getString('shop_id') ?? '');

      if (_shopId == null || _shopId! <= 0) {
        setState(() {
          _error = 'ไม่พบ shop_id ในเครื่อง กรุณาเข้าสู่ระบบใหม่';
          _loading = false;
        });
        return;
      }

      // 2) วันที่กรอง
      final fromAdmin = _toYmd(widget.dateInspection);
      final fromPrefs = _toYmd(prefs.getString('date_inspection'));
      _filterDateYmd = fromAdmin ?? fromPrefs;

      // sync ลง prefs
      await prefs.setInt('shop_id', _shopId!);
      if (_filterDateYmd != null) {
        await prefs.setString('date_inspection', _filterDateYmd!);
      }

      // 3) โหลดข้อมูลร้าน + คำขอ
      await _fetchShop(_shopId!);
      await _fetchRequestsByShopId(_shopId!);

      // เติมสถานะตั้งต้น
      _statusByRequest.clear();
      for (final r in _requests) {
        _statusByRequest[r.id] = (r.status ?? 'pending').toLowerCase();
      }

      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _error = 'เกิดข้อผิดพลาด: $e';
        _loading = false;
      });
    }
  }

  Future<void> _fetchShop(int id) async {
    final res = await ApiService.dio.get('/shops/$id');
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : (res.data['data'] as Map<String, dynamic>? ?? {});
    _shop = Shop.fromMap(data);
  }

  /// GET /requests/shop/{id}
  Future<void> _fetchRequestsByShopId(int id) async {
    final res = await ApiService.dio.get('/requests/shop/$id');

    // เคส 1: API แบบกลุ่มตามวัน
    if (res.data is List) {
      final List groups = res.data as List;

      final Map<int, InspectRequest> byId = {};
      for (final g in groups) {
        if (g is! Map) continue;
        final String? groupDate = g['dateInspection']?.toString();
        final String? groupLoc = _pickLocation(g); // location ระดับ group

        // กรองตามวันจากหน้าแอดมิน
        if (_filterDateYmd != null && !_sameYmd(groupDate, _filterDateYmd)) {
          continue;
        }

        final List reqs = (g['requests'] is List)
            ? g['requests'] as List
            : const [];
        for (final r in reqs) {
          if (r is! Map) continue;

          int _toInt(v) {
            if (v is int) return v;
            if (v is double) return v.toInt();
            return int.tryParse('${v ?? ''}') ?? 0;
          }

          String _toStr(v) => v?.toString() ?? '';

          final int reqId = _toInt(r['id']);
          if (reqId == 0) continue;

          final String vege = _toStr(r['vegeName']).trim();
          final String createdAt = _toStr(r['dateInspection']).isNotEmpty
              ? _toStr(r['dateInspection'])
              : (groupDate ?? '');
          final String? status = _toStr(r['status']).isNotEmpty
              ? _toStr(r['status'])
              : null;

          // location request-level ถ้าไม่มี fallback group
          final String? loc = _pickLocation(r) ?? groupLoc;

          if (byId.containsKey(reqId)) {
            final cur = byId[reqId]!;
            final next = cur.copyWith(
              veggies: vege.isNotEmpty ? [vege] : null,
              createdAt:
                  cur.createdAt ?? (createdAt.isNotEmpty ? createdAt : null),
              status: cur.status ?? status,
              location: cur.location ?? loc,
            );
            byId[reqId] = next;
          } else {
            byId[reqId] = InspectRequest(
              id: reqId,
              veggies: vege.isNotEmpty ? [vege] : <String>[],
              createdAt: createdAt.isNotEmpty ? createdAt : null,
              status: status,
              location: loc,
            );
          }
        }
      }

      _requests = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
      return;
    }

    // เคส 2: ฟอร์แมตอื่น (flat / data)
    List<dynamic> arr;
    if (res.data is Map && res.data['data'] is List) {
      arr = res.data['data'] as List;
    } else if (res.data is List) {
      arr = res.data as List;
    } else {
      arr = const [];
    }

    _requests = arr
        .whereType<Map<String, dynamic>>()
        .map((e) => InspectRequest.fromMap(e)) // fromMap รองรับ location แล้ว
        .where(
          (e) =>
              _filterDateYmd == null ||
              (_filterDateYmd != null &&
                  e.createdAt != null &&
                  _sameYmd(e.createdAt, _filterDateYmd)),
        )
        .toList();
  }

  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      if (res != null && res.files.isNotEmpty) {
        setState(() {
          _pickedFile = res.files.first;
          _pickedFileName = _pickedFile!.name;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('เลือกไฟล์ไม่สำเร็จ: $e')));
    }
  }

  // ===== Dialog สำเร็จ + กลับหน้าแอดมิน =====
  Future<void> _showSuccessDialog({
    required int approved,
    required int rejected,
    required int pending,
  }) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('บันทึกผลตรวจเสร็จสิ้น'),
        content: Text(
          'อัปเดตสำเร็จแล้ว\n'
          'approved: $approved รายการ\n'
          'rejected: $rejected รายการ\n'
          'pending: $pending รายการ',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('อยู่หน้านี้ต่อ'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _goBackToAdmin(); // ส่ง true กลับหน้าแอดมิน
            },
            child: const Text('กลับไปหน้าแอดมิน'),
          ),
        ],
      ),
    );
  }

  void _goBackToAdmin() {
    Navigator.of(context).pop(true);
  }

  // แปลงสถานะ -> ข้อความไทยสำหรับ field "result" (เก็บในตาราง results)
  String _resultTextFromStatus(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'ผ่านการตรวจสอบ';
      case 'rejected':
        return 'ไม่ผ่านการตรวจสอบ';
      case 'pending':
      default:
        return 'รอตรวจสอบ';
    }
  }

  // ===== helper สำหรับเช็ค/ปกติสถานะ =====
  String _normStatus(String? s) {
    final x = (s ?? '').toLowerCase();
    return (x == 'approved' || x == 'rejected' || x == 'pending')
        ? x
        : 'pending';
  }

  String _finalStatusFor(InspectRequest r) {
    return _normStatus(_statusByRequest[r.id] ?? r.status);
  }

  // helper: หาตำแหน่งร้านจาก request ตัวแรกที่มี location
  String? get _shopLocationFromData {
    // ถ้า caller ส่งมากับ widget ให้ใช้ก่อน
    final fromWidget = (widget.shopLocation ?? '').trim();
    if (fromWidget.isNotEmpty) return fromWidget;

    for (final r in _requests) {
      final s = r.location?.trim();
      if (s != null && s.isNotEmpty) return s;
    }
    return null;
  }

  // เปิด Google Maps จากสตริงพิกัด/ข้อความ
  Future<void> _openMapsByString(String loc) async {
    Uri url;
    final parts = loc.split(',');
    if (parts.length >= 2) {
      final lat = double.tryParse(parts[0].trim());
      final lng = double.tryParse(parts[1].trim());
      if (lat != null && lng != null) {
        url = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
        );
      } else {
        url = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(loc)}',
        );
      }
    } else {
      url = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(loc)}',
      );
    }

    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  // ========= helper: แปลง Shop -> JSON เต็มชุด =========
  Map<String, dynamic> _shopToJson(Shop s) {
    return {
      "id": s.id, // ✅ สำคัญมากสำหรับ backend (shop.id)
      "shopName": s.shopName,
      "houseNumber": s.houseNumber,
      "moo": s.moo,
      "street": s.street,
      "tumbon": s.tumbon,
      "amper": s.amper,
      "province": s.province,
      "phone": s.phone,
    };
  }

  // ===== กดบันทึก: POST results (เฉพาะ approved) + PUT requests (เฉพาะที่เปลี่ยน) =====
  Future<void> _submit() async {
    if (_shopId == null || _shop == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่พบข้อมูลร้าน')));
      return;
    }
    if (_requests.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่พบคำขอของร้านนี้')));
      return;
    }

    // สรุปตามสถานะ
    int approvedCount = 0;
    int rejectedCount = 0;
    int pendingCount = 0;

    // ---------- Phase 1: POST /results/create (เฉพาะ approved) ----------
    final List<Map<String, dynamic>> toPost = [];

    for (final r in _requests) {
      final raw = (_statusByRequest[r.id] ?? r.status ?? 'pending')
          .toLowerCase()
          .trim();
      final status =
          (raw == 'approved' || raw == 'rejected' || raw == 'pending')
          ? raw
          : 'pending';

      if (status == 'approved') approvedCount++;
      if (status == 'rejected') rejectedCount++;
      if (status == 'pending') pendingCount++;
      if (status != 'approved') continue; // results เฉพาะ approved

      final resultText = _resultTextFromStatus(status);
      final vegs = (r.veggies.isNotEmpty) ? r.veggies : <String>['ไม่ระบุ'];
      final loc = r.location ?? _shopLocationFromData ?? "";

      for (final v in vegs) {
        toPost.add({
          "shop": _shopToJson(_shop!), // ต้องมี shop.id อยู่แล้ว
          "request": {"id": r.id}, // 👈 ตรงนี้คือ req_id

          "shopName": _shop?.shopName ?? "",
          "vegeName": v,
          "result": resultText,
          "location": loc,
          if (_filterDateYmd != null) "dateInspection": _filterDateYmd,
        });
      }
    }

    final List<Map<String, dynamic>> postOk = [];
    final List<Map<String, dynamic>> postFail = [];
    final List<int> createdResultIds = []; // ✅ เก็บ id ที่สร้างสำเร็จ

    for (final body in toPost) {
      try {
        final res = await ApiService.dio.post(
          '/results/create',
          data: body,
          options: Options(contentType: 'application/json'),
        );
        final sc = res.statusCode ?? 0;
        if (sc >= 200 && sc < 300) {
          postOk.add({"req": body, "res": res.data});

          // ✅ พยายามดึง resultId จาก response
          final data = res.data;
          int? rid;
          if (data is Map) {
            // ลองหลายคีย์ที่พบบ่อย
            final cands = [
              data['id'],
              data['resultId'],
              data['resu_id'],
              data['resuId'],
            ];
            for (final c in cands) {
              if (c is int) {
                rid = c;
                break;
              }
              if (c is String) {
                final t = int.tryParse(c);
                if (t != null) {
                  rid = t;
                  break;
                }
              }
            }
          }
          if (rid != null) {
            createdResultIds.add(rid);
          } else {
            debugPrint(
              '[RESULTS] create OK แต่หา id ไม่เจอใน response: ${res.data}',
            );
          }
        } else {
          postFail.add({
            "req": body,
            "err": 'HTTP $sc ${res.statusMessage ?? ''}',
          });
        }
      } on DioException catch (e) {
        postFail.add({
          "req": body,
          "err":
              'Dio ${e.response?.statusCode ?? '-'} ${e.response?.data ?? e.message}',
        });
      } catch (e) {
        postFail.add({"req": body, "err": e.toString()});
      }
    }
    // ---------- Phase 1B: ถ้ามีไฟล์แนบ ให้ upload ไปยังผลตรวจที่เพิ่งสร้าง ----------
    if (_pickedFile != null && createdResultIds.isNotEmpty) {
      int ok = 0, fail = 0;
      for (final rid in createdResultIds) {
        final success = await _uploadCertificateForResult(rid);
        if (success)
          ok++;
        else
          fail++;
      }

      if (!mounted) return;
      if (fail == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('อัปโหลดใบรับรองเรียบร้อย')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'อัปโหลดใบรับรองสำเร็จ $ok รายการ / ล้มเหลว $fail รายการ',
            ),
          ),
        );
      }
    }

    // ---------- Phase 2: PUT /requests/{id}/status (เฉพาะที่เปลี่ยน) ----------
    final List<Map<String, dynamic>> putFail = [];

    for (final r in _requests) {
      final chosen = _finalStatusFor(r); // approved | rejected | pending
      final current = _normStatus(r.status); // เดิม

      if (chosen == current) {
        debugPrint('[REQUESTS] skip id=${r.id}, unchanged ($current)');
        continue;
      }

      try {
        final res = await ApiService.dio.put(
          '/requests/${r.id}/status',
          data: {"status": chosen},
          options: Options(contentType: 'application/json'),
        );
        final sc = res.statusCode ?? 0;
        if (sc >= 200 && sc < 300) {
          debugPrint('[REQUESTS] PUT OK id=${r.id}, $chosen');
        } else {
          debugPrint(
            '[REQUESTS] PUT FAIL id=${r.id}, code=$sc, body=${res.data}',
          );
          putFail.add({"id": r.id, "code": sc, "body": res.data});
        }
      } on DioException catch (e) {
        debugPrint(
          '[REQUESTS] Dio err id=${r.id} code=${e.response?.statusCode} data=${e.response?.data}',
        );
        putFail.add({"id": r.id, "err": e.response?.data ?? e.message});
      } catch (e) {
        debugPrint('[REQUESTS] err id=${r.id} $e');
        putFail.add({"id": r.id, "err": e.toString()});
      }
    }

    if (putFail.isNotEmpty && mounted) {
      final msg = putFail
          .map((x) => 'id=${x["id"]}:${x["code"] ?? x["err"]}')
          .join(' | ');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'อัปเดต requests ล้มเหลวบางส่วน: ${putFail.length} รายการ ($msg)',
          ),
        ),
      );
    }

    // ---------- สรุปผล & UI ----------
    if (!mounted) return;
    if (postFail.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("บันทึกผลตรวจเรียบร้อย")));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'บันทึกสำเร็จบางส่วน (${postOk.length}/${toPost.length})',
          ),
        ),
      );
    }

    await _showSuccessDialog(
      approved: approvedCount,
      rejected: rejectedCount,
      pending: pendingCount,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text("แจ้งผลตรวจ", style: TextStyle(fontSize: 24)),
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
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _bootstrap,
                        child: const Text('ลองใหม่'),
                      ),
                    ],
                  ),
                ),
              )
            : (_requests.isEmpty
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          // SECTION 1: ข้อมูลร้าน
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF2E7D32),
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
                                const Text(
                                  "ข้อมูลร้าน",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.badge_outlined),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "ชื่อร้าน",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _shop?.shopName ?? "—",
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                // ชื่อเจ้าของร้าน
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.person_outline),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "เจ้าของร้าน",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            "${_shop?.ownerFname ?? '-'} ${_shop?.ownerLname ?? ''}"
                                                .trim(),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.location_on_outlined),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "ที่อยู่",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _buildAddress(_shop),
                                            style: const TextStyle(
                                              fontSize: 16,
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                // เบอร์โทร (แตะเพื่อคัดลอก)
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.phone_outlined),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "เบอร์โทร",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          GestureDetector(
                                            onTap: () {
                                              final phone = _shop?.phone ?? '';
                                              if (phone.isNotEmpty) {
                                                Clipboard.setData(
                                                  ClipboardData(text: phone),
                                                );
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      "คัดลอกเบอร์โทรแล้ว",
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                            child: Text(
                                              _shop?.phone ?? '—',
                                              style: const TextStyle(
                                                fontSize: 16,
                                                color: Colors.blueAccent,
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                // ตำแหน่ง + เปิดแผนที่
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: Icon(Icons.place_outlined),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "ตำแหน่ง",
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _shopLocationFromData ?? "—",
                                            style: const TextStyle(
                                              fontSize: 16,
                                              height: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_shopLocationFromData != null)
                                      TextButton.icon(
                                        onPressed: () => _openMapsByString(
                                          _shopLocationFromData!,
                                        ),
                                        icon: const Icon(Icons.map),
                                        label: const Text("เปิดแผนที่"),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // SECTION 2: รายการคำขอ + Dropdown เปลี่ยนสถานะ
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF2E7D32),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  "คำขอตรวจของร้านนี้",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Column(
                                  children: _requests
                                      .map(
                                        (r) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8.0,
                                          ),
                                          child: _RequestCard(
                                            request: r,
                                            currentStatus:
                                                _statusByRequest[r.id] ??
                                                r.status ??
                                                'pending',
                                            onStatusChanged: (newStatus) {
                                              setState(() {
                                                _statusByRequest[r.id] =
                                                    newStatus;
                                              });
                                            },
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // SECTION 3: แนบไฟล์ผลตรวจ (UI)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF2E7D32),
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
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  "ไฟล์แนบผลตรวจ (ถ้ามี)",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: _pickFile,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text("อัปโหลดไฟล์ผลตรวจ"),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.grey),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                                if (_pickedFileName != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          "ไฟล์ที่เลือก: $_pickedFileName",
                                          style: const TextStyle(fontSize: 14),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => setState(() {
                                          _pickedFileName = null;
                                          _pickedFile = null;
                                        }),
                                        child: const Text("ลบไฟล์"),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // ปุ่มบันทึก
                          _fullWidthGreenButton(onPressed: _submit),
                          const SizedBox(height: 8),
                        ],
                      ),
                    )),
      ),
      backgroundColor: const Color(0xFFF5F5F5),
    );
  }

  // ปุ่มบันทึกสีเขียว เต็มความกว้าง
  Widget _fullWidthGreenButton({required VoidCallback onPressed}) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.green,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: const Text(
          "บันทึกผลตรวจ",
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }

  String _formatDate(String inputYmd) {
    final dt = DateTime.tryParse(inputYmd);
    if (dt == null) return inputYmd;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return '$dd/$mm/$yyyy';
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

  Future<MultipartFile?> _buildMultipartFileFromPicked() async {
    if (_pickedFile == null) return null;

    // ถ้ามี bytes มาโดยตรง
    if (_pickedFile!.bytes != null) {
      return MultipartFile.fromBytes(
        _pickedFile!.bytes!,
        filename: _pickedFile!.name,
      );
    }

    // กรณีมี path (Android/iOS/desktop)
    if ((_pickedFile!.path ?? '').isNotEmpty) {
      return await MultipartFile.fromFile(
        _pickedFile!.path!,
        filename: _pickedFile!.name,
      );
    }

    return null;
  }

  Future<bool> _uploadCertificateForResult(int resultId) async {
    final mf = await _buildMultipartFileFromPicked();
    if (mf == null) return false;

    final form = FormData.fromMap({
      'file': mf, // 👈 ชื่อตาม Postman
    });

    try {
      final res = await ApiService.dio.post(
        '/results/$resultId/certificate-upload',
        data: form,
        // ไม่ต้องกำหนด contentType เอง ให้ Dio จัด multipart boundary ให้อัตโนมัติ
      );
      final sc = res.statusCode ?? 0;
      return sc >= 200 && sc < 300;
    } catch (e) {
      debugPrint('[CERT-UPLOAD] fail for result=$resultId : $e');
      return false;
    }
  }
}

// ====== Models ======
class Shop {
  final int id;
  final String shopName;
  final String? houseNumber;
  final String? moo;
  final String? street;
  final String? tumbon;
  final String? amper;
  final String? province;
  final String? phone;

  // ✅ เพิ่มใหม่
  final String? ownerFname;
  final String? ownerLname;

  // ✅ ช่วยรวมชื่อ-นามสกุล
  String get ownerFullName {
    final fn = (ownerFname ?? '').trim();
    final ln = (ownerLname ?? '').trim();
    final s = [fn, ln].where((e) => e.isNotEmpty).join(' ').trim();
    return s;
  }

  Shop({
    required this.id,
    required this.shopName,
    this.houseNumber,
    this.moo,
    this.street,
    this.tumbon,
    this.amper,
    this.province,
    this.phone,
    this.ownerFname, // ✅
    this.ownerLname, // ✅
  });

  factory Shop.fromMap(Map<String, dynamic> json) {
    String? _str(dynamic v) => v == null ? null : v.toString();

    return Shop(
      id: (json['id'] ?? json['shop_id']) is int
          ? (json['id'] ?? json['shop_id'])
          : int.tryParse((json['id'] ?? json['shop_id']).toString()) ?? 0,
      shopName: (json['shopName'] ?? json['shop_name'] ?? '').toString(),
      houseNumber: _str(json['houseNumber'] ?? json['shop_housenumber']),
      moo: _str(json['moo'] ?? json['shop_moo']),
      street: _str(json['street'] ?? json['shop_street']),
      tumbon: _str(json['tumbon'] ?? json['shop_tumbon']),
      amper: _str(json['amper'] ?? json['shop_amper']),
      province: _str(json['province'] ?? json['shop_province']),
      phone: _str(json['phone'] ?? json['shop_phone']),

      // ✅ map ให้ครอบคลุมคีย์ที่เป็นไปได้
      ownerFname: _str(
        json['ownerFname'] ?? json['owner_fname'] ?? json['ownerFirstName'],
      ),
      ownerLname: _str(
        json['ownerLname'] ?? json['owner_lname'] ?? json['ownerLastName'],
      ),
    );
  }
}

/// คำขอ 1 รายการ (immutable) + copyWith สำหรับรวมข้อมูล
class InspectRequest {
  final int id;
  final List<String> veggies; // รายชื่อผัก
  final String? createdAt; // dateInspection
  final String? status;
  final String? location; // รับจากคำขอ

  InspectRequest({
    required this.id,
    required this.veggies,
    this.createdAt,
    this.status,
    this.location,
  });

  InspectRequest copyWith({
    List<String>? veggies,
    String? createdAt,
    String? status,
    String? location,
  }) {
    final merged = <String>[
      ...this.veggies,
      if (veggies != null) ...veggies,
    ].where((e) => e.trim().isNotEmpty).toList();

    final seen = <String>{};
    final uniqueVeggies = <String>[];
    for (final v in merged) {
      if (seen.add(v)) uniqueVeggies.add(v);
    }

    return InspectRequest(
      id: id,
      veggies: uniqueVeggies,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      location: location ?? this.location,
    );
  }

  factory InspectRequest.fromMap(Map<String, dynamic> json) {
    String _s(dynamic v) => (v?.toString() ?? '');

    // veggie names
    final singleVeg = (_s(json['vegeName']).trim().isNotEmpty
        ? _s(json['vegeName'])
        : _s(json['req_vegename']));
    List<String> vegs;
    if (singleVeg.trim().isNotEmpty) {
      vegs = [singleVeg];
    } else {
      final rawVeg =
          json['veggies'] ??
          json['items'] ??
          json['vegetables'] ??
          json['veggie_list'];
      if (rawVeg is List) {
        vegs = rawVeg.map((e) => e.toString()).toList();
      } else if (rawVeg is String) {
        vegs = rawVeg
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      } else {
        vegs = [];
      }
    }

    // location (รองรับหลายคีย์)
    String? loc;
    final loc1 = _s(json['location']).trim();
    final loc2 = _s(json['req_location']).trim();
    final loc3 = _s(json['requestLocation']).trim();
    if (loc1.isNotEmpty)
      loc = loc1;
    else if (loc2.isNotEmpty)
      loc = loc2;
    else if (loc3.isNotEmpty)
      loc = loc3;
    if (loc == null || loc.isEmpty) {
      final lat = (_s(json['lat']).trim().isNotEmpty
          ? _s(json['lat']).trim()
          : _s(json['latitude']).trim());
      final lng = (_s(json['lng']).trim().isNotEmpty
          ? _s(json['lng']).trim()
          : _s(json['longitude']).trim());
      if (lat.isNotEmpty && lng.isNotEmpty) loc = '$lat,$lng';
    }

    return InspectRequest(
      id: (json['id'] ?? json['request_id']) is int
          ? (json['id'] ?? json['request_id'])
          : int.tryParse((json['id'] ?? json['request_id']).toString()) ?? 0,
      veggies: vegs,
      createdAt: _s(json['dateInspection']).isNotEmpty
          ? _s(json['dateInspection'])
          : _s(json['created_at']),
      status: _s(json['status']).isNotEmpty ? _s(json['status']) : null,
      location: (loc?.isNotEmpty ?? false) ? loc : null,
    );
  }
}

/// การ์ดคำขอ + Dropdown เปลี่ยนสถานะ
class _RequestCard extends StatelessWidget {
  final InspectRequest request;
  final String currentStatus;
  final ValueChanged<String> onStatusChanged;

  static const List<String> _statusOptions = [
    'pending',
    'approved',
    'rejected',
  ];

  const _RequestCard({
    required this.request,
    required this.currentStatus,
    required this.onStatusChanged,
  });

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'approved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'pending':
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final allowed = _statusOptions.toSet();
    final dropdownValue = allowed.contains(currentStatus.toLowerCase())
        ? currentStatus.toLowerCase()
        : 'pending';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "คำขอ",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.blueGrey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blueGrey.shade100),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: dropdownValue,
                    items: _statusOptions
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(
                              s,
                              style: TextStyle(
                                color: _statusColor(s),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onStatusChanged(v.toLowerCase());
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (request.veggies.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: request.veggies
                  .map(
                    (v) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        border: Border.all(color: Colors.green.shade200),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        v,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}
