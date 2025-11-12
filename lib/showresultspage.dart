import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
// ✅ ใช้เส้นทางเดียวกับ Shoppage
import 'package:safevege/config/api_service.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

/// หน้าดู "ผลการตรวจ" ของร้าน (เฉพาะรายการที่อนุมัติแล้ว)
class Showresultspage extends StatefulWidget {
  const Showresultspage({super.key, required this.shopId, this.shopName});

  final int shopId;
  final String? shopName;

  @override
  State<Showresultspage> createState() => _ShowresultspageState();
}

// ---------- MODEL ----------
class _ResultItem {
  final int? shopId;
  final String vegeName;
  final String resultText;
  final String? testedDate;
  final String? certificateUrl;
  final String? certificateImageUrl;
  final String? locationText; // lat,lng
  final int? resultId; // ✅ resu_id สำหรับสร้าง URL ใบรับรอง

  _ResultItem({
    this.shopId,
    required this.vegeName,
    required this.resultText,
    this.testedDate,
    this.certificateUrl,
    this.certificateImageUrl,
    this.locationText,
    this.resultId,
  });
}

// ---------- HEADER MODEL ----------
class _ShopHeader {
  final int id;
  final String shopName;
  final String ownerFullName;
  final String address; // รวม houseNumber, moo, street, tumbon, amper, province
  final String phone;
  final String? latlng; // มาจาก shopLocation ของแถว approved

  _ShopHeader({
    required this.id,
    required this.shopName,
    required this.ownerFullName,
    required this.address,
    required this.phone,
    this.latlng,
  });
}

class _ShowresultspageState extends State<Showresultspage> {
  bool _loading = true;
  String? _error;
  List<_ResultItem> _items = [];

  _ShopHeader? _shopHeader; // ✅ ส่วนหัวร้านจาก /requests/status/approved

  // ----- THEME -----
  static const _brandAppBar = Color.fromARGB(255, 129, 236, 132);
  static const _panelBg = Colors.white;
  static const _screenBg = Color(0xFFEFEFEF);

  // ---- API (ใช้ .env ที่ลงท้าย /api ได้เลย) ----
  String get _apiBase =>
      (dotenv.env['BACKEND_API_URL'] ?? 'http://10.0.2.2:8081/api').trim();

  // ผลตรวจของร้านนี้
  String get _listUrl => _joinUrl(_apiBase, '/results/shop/${widget.shopId}');
  // รายการคำขอที่ approved (ดึงมาเพื่อประกอบหัวร้าน)
  String get _approvedListUrl =>
      _joinUrl(_apiBase, '/requests/status/approved');

  // ✅ ฟังก์ชันสร้าง URL ใบรับรองให้เหมือน Shoppage (normalize baseUrl)
  String _certUrlByResuId(int id) {
    var base = ApiService.dio.options.baseUrl.trim();
    base = base.replaceFirst(RegExp(r'/api$'), ''); // กันซ้ำ /api/api
    base = base.replaceAll(RegExp(r'/+$'), '');
    return '$base/api/results/$id/certificate';
  }

  // ---------- HELPERS ----------
  String _joinUrl(String base, String path) {
    final b = base.trim().replaceAll(RegExp(r'/+$'), '');
    final p = path.trim().replaceAll(RegExp(r'^/+'), '');
    return '$b/$p';
  }

  String _str(dynamic v) => v?.toString().trim() ?? '';

  // ✅ รองรับทั้ง status/result และ resu_result และคำว่า "ผ่าน"
  bool _isApprovedMap(Map raw) {
    final candidates = [
      raw['result'],
      raw['status'],
      raw['resuResult'],
      raw['resu_result'],
    ];
    final s = candidates
        .firstWhere(
          (v) => v != null && v.toString().trim().isNotEmpty,
          orElse: () => '',
        )
        .toString()
        .toLowerCase();
    return s == 'approved' || s.contains('ผ่าน');
  }

  String _buildAddress(Map<String, dynamic> shop) {
    // รองรับ key ไทย/อังกฤษตาม response ตัวอย่าง
    final house = _str(shop['houseNumber']);
    final moo = _str(shop['moo']);
    final street = _str(shop['street']);
    final tumbon = _str(shop['tumbon']);
    final amper = _str(shop['amper']);
    final province = _str(shop['province']);

    final parts = <String>[];
    if (house.isNotEmpty) parts.add('บ้านเลขที่ $house');
    if (moo.isNotEmpty) parts.add('ม.$moo');
    if (street.isNotEmpty) parts.add(street);
    if (tumbon.isNotEmpty) parts.add('ต.$tumbon');
    if (amper.isNotEmpty) parts.add('อ.$amper');
    if (province.isNotEmpty) parts.add('จ.$province');

    return parts.join(' ');
  }

  // ---------- ACTIONS ----------
  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่สามารถเปิดลิงก์ได้')));
    }
  }

  Future<void> _navigateTo(String? latlng) async {
    if (latlng == null || latlng.isEmpty || !latlng.contains(',')) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ไม่มีพิกัดสำหรับนำทาง')));
      return;
    }
    final parts = latlng.split(',');
    final lat = parts[0].trim();
    final lng = parts[1].trim();
    final url = 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng';
    await _openUrl(url);
  }

  // bottom sheet สำหรับ PDF — ฝัง Viewer อยู่ในหน้านี้เลย
  Future<void> _openCertificatePdf(
    String? url, {
    required String titleTop,
  }) async {
    if (url == null || url.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ยังไม่มีลิงก์ใบรับรอง')));
      return;
    }

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) {
        return SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.95,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (context, scrollCtrl) {
              return Column(
                children: [
                  // ── แถบหัวข้อ + ปุ่มปิด ─────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.picture_as_pdf, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            titleTop,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'ปิด',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1),

                  // ── ตัว Viewer (เต็มพื้นที่) ─────────────────────────
                  Expanded(
                    child: Container(
                      color: Colors.white,
                      child: SfPdfViewer.network(
                        url,
                        canShowPaginationDialog: true,
                        canShowScrollHead: true,
                        canShowScrollStatus: true,
                        enableTextSelection: true,
                        onDocumentLoadFailed: (details) {
                          // ถ้าโหลด PDF ล้มเหลว แจ้งเตือน
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'เปิด PDF ไม่สำเร็จ: ${details.error}',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  // ---------- FETCH ----------
  Future<void> _fetch() async {
    try {
      setState(() {
        _loading = true;
        _error = null;
      });

      final dio = Dio();

      // เรียกพร้อมกันทั้ง "ผลตรวจ" และ "approved requests"
      final responses = await Future.wait([
        dio.get(_listUrl, options: Options(validateStatus: (_) => true)),
        dio.get(
          _approvedListUrl,
          options: Options(validateStatus: (_) => true),
        ),
      ]);

      final resResults = responses[0];
      final resApproved = responses[1];

      // --- ตรวจผลตรวจของร้าน ---
      if (resResults.statusCode != 200) {
        setState(() {
          _loading = false;
          _error =
              'โหลดผลตรวจไม่สำเร็จ (${resResults.statusCode}) ที่ $_listUrl';
        });
        return;
      }

      final data = resResults.data;
      late final List list;
      if (data is List) {
        list = data;
      } else if (data is Map && data['data'] is List) {
        list = data['data'] as List;
      } else {
        setState(() {
          _loading = false;
          _error =
              'รูปแบบข้อมูลผลตรวจไม่ถูกต้อง (ต้องเป็น List หรือ {data: List})';
        });
        return;
      }

      final rows = <_ResultItem>[];
      for (final e0 in list) {
        if (e0 is! Map) continue;
        final e = e0.cast<String, dynamic>();

        // ถ้า endpoint คืนเฉพาะ "ผ่าน" อยู่แล้ว บรรทัดนี้จะผ่านเสมอ
        if (!_isApprovedMap(e)) continue;

        // หา resu_id
        final resuIdStr = (e['resuId'] ?? e['resu_id'] ?? e['id'])?.toString();
        final resuId = (resuIdStr != null && resuIdStr.isNotEmpty)
            ? int.tryParse(resuIdStr)
            : null;

        // URL ใบรับรอง
        String? cert = e['certificateUrl']?.toString();
        if ((cert == null || cert.isEmpty) && resuId != null && resuId > 0) {
          cert = _certUrlByResuId(resuId);
        }

        rows.add(
          _ResultItem(
            shopId: (e['shopId'] is int)
                ? e['shopId'] as int
                : int.tryParse('${e['shopId'] ?? e['shop_id']}'),
            vegeName:
                (e['vegeName'] ??
                        e['resuVegename'] ??
                        e['resu_vegename'] ??
                        e['vegetableName'] ??
                        e['name'] ??
                        '-')
                    .toString(),
            resultText:
                (e['result'] ??
                        e['status'] ??
                        e['resuResult'] ??
                        e['resu_result'] ??
                        '')
                    .toString(),
            testedDate: (e['dateInspection'] ?? e['testedDate'] ?? e['date'])
                ?.toString(),
            certificateUrl: cert,
            certificateImageUrl: null,
            locationText:
                (e['location'] ??
                        e['resuLocation'] ??
                        e['resu_location'] ??
                        e['shopLocation'] ??
                        e['latlng'] ??
                        e['latLng'])
                    ?.toString(),
            resultId: resuId,
          ),
        );
      }

      // --- ตรวจ approved requests เพื่อสร้างส่วนหัวร้าน ---
      _ShopHeader? header;
      if (resApproved.statusCode == 200) {
        final approvedData = resApproved.data;
        if (approvedData is List) {
          // หาแถวที่ shop.id ตรงกับร้านนี้
          final match = approvedData.cast<Map>().firstWhere(
            (m) =>
                (m['shop'] is Map) &&
                (int.tryParse('${m['shop']['id']}') == widget.shopId),
            orElse: () => <String, dynamic>{},
          );

          if (match.isNotEmpty) {
            final shop = Map<String, dynamic>.from(match['shop'] as Map);
            final shopName = _str(shop['shopName']);
            final ownerFull =
                '${_str(shop['ownerFname'])} ${_str(shop['ownerLname'])}'
                    .trim();
            final addr = _buildAddress(shop);
            final phone = _str(shop['phone']);
            final latlng = _str(match['shopLocation']); // จากรายการ approved

            header = _ShopHeader(
              id: widget.shopId,
              shopName: shopName.isNotEmpty
                  ? shopName
                  : (widget.shopName ?? ''),
              ownerFullName: ownerFull.isNotEmpty ? ownerFull : '-',
              address: addr.isNotEmpty ? addr : '-',
              phone: phone.isNotEmpty ? phone : '-',
              latlng: latlng.isNotEmpty ? latlng : null,
            );
          }
        }
      } else {
        // ไม่ fail ทั้งหน้า แค่ log ไว้
        // ignore: avoid_print
        print(
          'WARN: approved list ${resApproved.statusCode} at $_approvedListUrl',
        );
      }

      if (!mounted) return;
      setState(() {
        _items = rows;
        _shopHeader = header; // อาจเป็น null ถ้าไม่พบใน approved
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'เชื่อมต่อ API ไม่ได้: $e';
      });
    }
  }

  // ---------- LIFECYCLE ----------
  @override
  void initState() {
    super.initState();
    _fetch();
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final titleName = (_shopHeader?.shopName?.isNotEmpty ?? false)
        ? _shopHeader!.shopName
        : (widget.shopName ?? 'ผลการตรวจ');

    return Scaffold(
      backgroundColor: _screenBg,
      appBar: AppBar(
        automaticallyImplyLeading: true,
        title: Text('ผลการตรวจ • $titleName'),
        backgroundColor: _brandAppBar,
        actions: [
          IconButton(
            tooltip: 'รีเฟรช',
            onPressed: _fetch,
            icon: const Icon(Icons.refresh, color: Colors.black),
          ),
        ],
      ),
      body: Column(
        children: [
          // ───────────────────────────────
          // 🔼 ส่วนหัวข้อมูลร้านค้า (จาก approved)
          // ───────────────────────────────
          if (_shopHeader != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _panelBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.green.shade400, // ✅ เส้นขอบสีเขียว
                  width: 2, // ✅ หนาขึ้นให้เห็นชัด
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 🔹 (คงโค้ดส่วนเดิมไว้ทั้งหมด)

                  // ชื่อร้าน
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Icon(Icons.store_mall_directory, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _shopHeader!.shopName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // เจ้าของ
                  Row(
                    children: [
                      const Icon(Icons.person, size: 18, color: Colors.black54),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'เจ้าของร้าน: ${_shopHeader!.ownerFullName}',
                          style: const TextStyle(color: Colors.black87),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // ที่อยู่
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 18,
                        color: Colors.black54,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _shopHeader!.address,
                          style: const TextStyle(color: Colors.black87),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // โทรศัพท์ + ปุ่มนำทาง (ใช้ shopLocation จาก approved)
                  Row(
                    children: [
                      const Icon(Icons.call, size: 18, color: Colors.black54),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () async {
                          final tel = _shopHeader!.phone;
                          if (tel.isNotEmpty) {
                            final uri = Uri.parse('tel:$tel');
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri);
                            }
                          }
                        },
                        child: Text(
                          _shopHeader!.phone,
                          style: const TextStyle(
                            color: Colors.blue,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (_shopHeader!.latlng != null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: Colors.black,
                              width: 1.2,
                            ),
                            backgroundColor: Colors.white,
                          ),
                          onPressed: () => _navigateTo(_shopHeader!.latlng),
                          icon: const Icon(
                            Icons.directions,
                            color: Colors.black,
                          ),
                          label: const Text(
                            'นำทาง',
                            style: TextStyle(color: Colors.black),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

          // ───────────────────────────────
          // 🔽 ส่วนรายการผลตรวจ
          // ───────────────────────────────
          Expanded(
            child: RefreshIndicator(
              onRefresh: _fetch,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : (_error != null)
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 60),
                        const Center(
                          child: Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.red,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: ElevatedButton.icon(
                            onPressed: _fetch,
                            icon: const Icon(Icons.refresh),
                            label: const Text('ลองใหม่'),
                          ),
                        ),
                        const SizedBox(height: 60),
                      ],
                    )
                  : Container(
                      color: _panelBg,
                      child: (_items.isEmpty)
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 60),
                                Center(
                                  child: Icon(
                                    Icons.inbox_outlined,
                                    size: 48,
                                    color: Colors.black45,
                                  ),
                                ),
                                SizedBox(height: 12),
                                Center(
                                  child: Text('ยังไม่มีรายการผลตรวจที่ผ่าน'),
                                ),
                                SizedBox(height: 60),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 16),
                              itemBuilder: (context, index) {
                                final it = _items[index];
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.verified,
                                      color: Colors.green,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            it.vegeName,
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (it.testedDate != null)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 2,
                                              ),
                                              child: Text(
                                                'วันที่ตรวจ: ${it.testedDate}',
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // ✅ ปุ่มใบรับรอง: ใช้ resu_id ก่อนเหมือน Shoppage
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      onPressed: () {
                                        final rid = it.resultId;
                                        final url = (rid != null && rid > 0)
                                            ? _certUrlByResuId(rid)
                                            : it.certificateUrl;

                                        _openCertificatePdf(
                                          url,
                                          titleTop: 'ผัก: ${it.vegeName}',
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.picture_as_pdf,
                                        color: Colors.white,
                                      ),
                                      label: const Text(
                                        'ใบรับรอง',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (it.locationText != null)
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          side: const BorderSide(
                                            color: Colors.black,
                                            width: 1.5,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          backgroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            _navigateTo(it.locationText),
                                        icon: const Icon(
                                          Icons.directions,
                                          color: Colors.black,
                                        ),
                                        label: const Text(
                                          'นำทาง',
                                          style: TextStyle(color: Colors.black),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                    ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
        label: const Text('ปิด'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }
}
