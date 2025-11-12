import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shoppage.dart';
import 'loginadminpage.dart';
import 'registerpage.dart';
import 'showlocationpage.dart'; // ⬅️ เพิ่มเพื่อกลับสู่หน้าแผนที่

// เรียก API
import 'package:safevege/repositories/auth_repository.dart';

class Loginuserpage extends StatefulWidget {
  const Loginuserpage({super.key});

  @override
  State<Loginuserpage> createState() => _LoginuserpageState();
}

class _LoginuserpageState extends State<Loginuserpage> {
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final _authRepo = AuthRepository();

  bool _obscurePw = true;
  bool _loading = false;
  String? _error;
  bool _rememberMe = false; // ✅ ตัวเลือกจดจำบัญชีของฉัน

  bool get _canSubmit =>
      _usernameCtrl.text.trim().isNotEmpty &&
      _passwordCtrl.text.trim().isNotEmpty;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _goHomeResetStack() async {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ShowLocationPage()),
      (route) => false,
    );
  }

  Future<void> _doLogin() async {
    if (_loading) return;
    if (!_canSubmit) {
      setState(() => _error = "กรอก Username และ Password ให้ครบ");
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final Map<String, dynamic> result = await _authRepo.login(
        _usernameCtrl.text.trim(),
        _passwordCtrl.text.trim(),
      );

      if (!mounted) return;

      final bool success = result['success'] == true;
      final dynamic shopIdRaw = result['shop_id'];

      if (success && shopIdRaw != null) {
        final int shopId = (shopIdRaw is int)
            ? shopIdRaw
            : int.tryParse(shopIdRaw.toString()) ?? -1;

        if (shopId <= 0) {
          setState(() => _error = "รูปแบบ shop_id ไม่ถูกต้อง");
          return;
        }

        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('shop_id', shopId);
        await prefs.setBool('remember_me', _rememberMe);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("เข้าสู่ระบบสำเร็จ")),
        );

        // ไปหน้า Shoppage ด้วย pushReplacement (สแต็กยังมี ShowLocation อยู่ด้านล่าง)
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const Shoppage()),
        );
      } else {
        setState(() => _error = "เข้าสู่ระบบไม่สำเร็จ");
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = "รหัสผ่านหรือชื่อผู้ใช้ไม่ถูกต้อง");
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final border = const OutlineInputBorder();

    return WillPopScope( // ⬅️ ดักปุ่ม Back ของระบบ
      onWillPop: () async {
        await _goHomeResetStack();
        return false; // เราจัดการเองแล้ว
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: const Text("เข้าสู่ระบบร้านค้า", style: TextStyle(fontSize: 24)),
          backgroundColor: const Color.fromARGB(255, 129, 236, 132),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _goHomeResetStack, // ⬅️ กลับแบบรีเซ็ตสแต็ก ป้องกันจอดำ
          ),
        ),

        // ✅ ปุ่มผู้ดูแลอยู่ล่างจออย่างพอดี
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color.fromARGB(255, 63, 141, 63), width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const Loginadminpage()),
              );
            },
            child: const Text(
              "เข้าสู่ระบบผู้ดูแล",
              style: TextStyle(fontSize: 16, color: Colors.black),
            ),
          ),
        ),

        // ✅ ส่วนเนื้อหาหลัก
        body: LayoutBuilder(
          builder: (context, constraints) {
            final viewInsetsBottom = MediaQuery.of(context).viewInsets.bottom;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + viewInsetsBottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - viewInsetsBottom,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 32),

                      // Username
                      TextField(
                        controller: _usernameCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: "Username",
                          border: border,
                          prefixIcon: const Icon(Icons.person),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 16),

                      // Password
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePw,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _doLogin(), // ⬅️ กด Enter เพื่อ Login
                        decoration: InputDecoration(
                          labelText: "Password",
                          border: border,
                          prefixIcon: const Icon(Icons.lock),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePw ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _obscurePw = !_obscurePw),
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),

                      const SizedBox(height: 8),

                      // ✅ Checkbox “จดจำบัญชีของฉัน”
                      CheckboxListTile(
                        title: const Text("จดจำบัญชีของฉัน"),
                        value: _rememberMe,
                        onChanged: (v) => setState(() => _rememberMe = v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                      ),

                      const SizedBox(height: 8),

                      // Error
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(_error!, style: const TextStyle(color: Colors.red)),
                        ),

                      // ปุ่มเข้าสู่ระบบ
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: (_loading || !_canSubmit) ? null : _doLogin,
                        child: _loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text("เข้าสู่ระบบ", style: TextStyle(fontSize: 18, color: Colors.white)),
                      ),

                      const SizedBox(height: 16),

                      // เส้นแบ่ง
                      const Row(
                        children: [
                          Expanded(child: Divider(thickness: 1)),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8.0),
                            child: Text("หรือ"),
                          ),
                          Expanded(child: Divider(thickness: 1)),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // ปุ่มสมัครสมาชิก
                      OutlinedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const Registerpage()),
                          );
                        },
                        child: const Text("สมัครสมาชิก", style: TextStyle(fontSize: 18)),
                      ),

                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
