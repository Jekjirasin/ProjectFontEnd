import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safevege/config/api_service.dart'; // ✅ ใช้ Dio ที่ตั้งค่าไว้ของโปรเจกต์
import 'adminpage.dart';

class Loginadminpage extends StatefulWidget {
  const Loginadminpage({super.key});

  @override
  State<Loginadminpage> createState() => _LoginadminpageState();
}

class _LoginadminpageState extends State<Loginadminpage> {
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  bool _obscurePw = true;
  bool _loading = false;
  String? _error;

  bool get _canSubmit =>
      _usernameCtrl.text.trim().isNotEmpty &&
      _passwordCtrl.text.trim().isNotEmpty;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _doAdminLogin() async {
    if (!_canSubmit) {
      setState(() => _error = "กรุณากรอก Admin Username และ Password ให้ครบ");
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // 👇 เรียก API /admin
      final res = await ApiService.dio.post(
        '/admin/login',
        data: {
          'name': _usernameCtrl.text.trim(),
          'password': _passwordCtrl.text.trim(),
        },
      );

      final data = res.data;
      final String message = data.toString(); // response เป็น string ตรง ๆ

      if (!mounted) return;

      if (message.contains("Admin login success")) {
        // ✅ เก็บสถานะลง SharedPreferences (ถ้าต้องการจำว่า admin login อยู่)
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('is_admin_logged_in', true);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("เข้าสู่ระบบผู้ดูแลสำเร็จ")),
        );

        // 👉 ไปหน้า Adminpage
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const Adminpage()),
        );
      } else {
        setState(() => _error = "เข้าสู่ระบบผู้ดูแลไม่สำเร็จ");
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inputBorder = const OutlineInputBorder();

    return Scaffold(
      appBar: AppBar(
        title: const Text("เข้าสู่ระบบผู้ดูแลloginadminpage.dart", style: TextStyle(fontSize: 24)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 32),

            // Username
            TextField(
              controller: _usernameCtrl,
              decoration: InputDecoration(
                labelText: "Admin Username",
                border: inputBorder,
                prefixIcon: const Icon(Icons.admin_panel_settings),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            // Password
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePw,
              decoration: InputDecoration(
                labelText: "Password",
                border: inputBorder,
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon: Icon(_obscurePw ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscurePw = !_obscurePw),
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),

            // ปุ่มเข้าสู่ระบบผู้ดูแล
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: (_loading || !_canSubmit) ? null : _doAdminLogin,
              child: _loading
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text("เข้าสู่ระบบผู้ดูแล",
                      style: TextStyle(fontSize: 18, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
