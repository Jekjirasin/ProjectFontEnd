import 'package:flutter/material.dart';
import 'package:safevege/repositories/shop_repository.dart';

class Registerpage extends StatefulWidget {
  const Registerpage({super.key});

  @override
  State<Registerpage> createState() => _RegisterpageState();
}

class _RegisterpageState extends State<Registerpage> {
  final _formKey = GlobalKey<FormState>();

  // Section 1: ข้อมูลส่วนตัว + ร้าน
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _shopNameCtrl = TextEditingController();
  final _houseNoCtrl = TextEditingController();
  final _mooCtrl = TextEditingController();
  final _streetCtrl = TextEditingController();
  final _subdistrictCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _provinceCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  // Section 2: บัญชีผู้ใช้
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  bool _obscurePw = true;
  bool _obscurePw2 = true;

  // State
  final _repo = ShopRepository();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _shopNameCtrl.dispose();
    _houseNoCtrl.dispose();
    _mooCtrl.dispose();
    _streetCtrl.dispose();
    _subdistrictCtrl.dispose();
    _districtCtrl.dispose();
    _provinceCtrl.dispose();
    _phoneCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_passwordCtrl.text != _confirmPwCtrl.text) {
      setState(() => _error = 'รหัสผ่านไม่ตรงกัน');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _repo.registerShop(
        ownerFname: _firstNameCtrl.text.trim(),
        ownerLname: _lastNameCtrl.text.trim(),
        username: _usernameCtrl.text.trim(),
        password: _passwordCtrl.text,
        shopName: _shopNameCtrl.text.trim(),
        // ถ้าหลังบ้านต้องการ location แยกจาก province ให้เปลี่ยนตรงนี้
        location: _provinceCtrl.text.trim(),
        amper: _districtCtrl.text.trim(),
        houseNumber: _houseNoCtrl.text.trim(),
        moo: _mooCtrl.text.trim(),
        street: _streetCtrl.text.trim(),
        tumbon: _subdistrictCtrl.text.trim(),
        province: _provinceCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
      );

      if (!mounted) return;

      // ✅ ยอมรับข้อความสำเร็จแบบไม่สนตัวพิมพ์/ช่องว่าง
      final ok = result.trim().toLowerCase().contains('success');

      if (ok) {
        setState(() => _error = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('สมัครสมาชิกสำเร็จ')),
        );
        Navigator.pop(context); // กลับหน้าเดิม (เช่น Login)
      } else {
        setState(() => _error = 'สมัครไม่สำเร็จ: $result');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'เกิดข้อผิดพลาด: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final sectionBg = const Color(0xFFE7F5E7);

    return Scaffold(
      appBar: AppBar(
        title: const Text("สมัครสมาชิกregisterpage.dart", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // SECTION 1 ---------------------------------------------------
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: sectionBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('ข้อมูลร้าน/ผู้สมัคร',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),

                      // ชื่อ-นามสกุล
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _firstNameCtrl,
                              decoration: _dec('ชื่อ'),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? 'กรอกชื่อ' : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _lastNameCtrl,
                              decoration: _dec('นามสกุล'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'กรอกนามสกุล'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _shopNameCtrl,
                        decoration: _dec('ชื่อร้าน'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรอกชื่อร้าน'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      // บ้านเลขที่ / หมู่
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _houseNoCtrl,
                              decoration: _dec('บ้านเลขที่'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'กรอกบ้านเลขที่'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _mooCtrl,
                              decoration: _dec('หมู่'),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? 'กรอกหมู่' : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _streetCtrl,
                        decoration: _dec('ถนน'),
                      ),
                      const SizedBox(height: 12),

                      // ตำบล / อำเภอ
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _subdistrictCtrl,
                              decoration: _dec('ตำบล'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'กรอกตำบล'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _districtCtrl,
                              decoration: _dec('อำเภอ'),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'กรอกอำเภอ'
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _provinceCtrl,
                        decoration: _dec('จังหวัด'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'กรอกจังหวัด' : null,
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: _dec('เบอร์โทรศัพท์'),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'กรอกเบอร์โทรศัพท์';
                          }
                          final onlyDigits = v.replaceAll(RegExp(r'\D'), '');
                          if (onlyDigits.length < 9) {
                            return 'รูปแบบเบอร์โทรไม่ถูกต้อง';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // SECTION 2 ---------------------------------------------------
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: sectionBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('บัญชีผู้ใช้',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _usernameCtrl,
                        decoration: _dec('ชื่อผู้ใช้'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'กรอกชื่อผู้ใช้'
                            : null,
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePw,
                        decoration: _dec('สร้างรหัสผ่าน').copyWith(
                          suffixIcon: IconButton(
                            icon: Icon(
                                _obscurePw ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _obscurePw = !_obscurePw),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'กรอกรหัสผ่าน';
                          if (v.length < 6) return 'รหัสผ่านอย่างน้อย 6 ตัวอักษร';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),

                      TextFormField(
                        controller: _confirmPwCtrl,
                        obscureText: _obscurePw2,
                        decoration: _dec('ยืนยันรหัสผ่าน').copyWith(
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePw2
                                ? Icons.visibility_off
                                : Icons.visibility),
                            onPressed: () =>
                                setState(() => _obscurePw2 = !_obscurePw2),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'กรอกยืนยันรหัสผ่าน';
                          if (v != _passwordCtrl.text) return 'รหัสผ่านไม่ตรงกัน';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),

                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'สมัครสมาชิก',
                            style: TextStyle(color: Colors.white, fontSize: 16),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
