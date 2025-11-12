import 'package:flutter/material.dart';

class Certificate extends StatefulWidget {
  const Certificate({super.key});

  @override
  State<Certificate> createState() => _CertificateState();
}

class _CertificateState extends State<Certificate> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // แสดงปุ่ม back อัตโนมัติเมื่อมีหน้าเดิมอยู่ใน stack
        title: const Text("ใบรับรองcertificatepage.dart", style: TextStyle(fontSize: 20)),
        backgroundColor: const Color.fromARGB(255, 129, 236, 132),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Column(
            children: [
              // การ์ดใบรับรอง (สีเขียวอ่อน ขอบโค้ง)
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5EFD5), // เขียวอ่อนคล้ายภาพ
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Transform.rotate(
                      angle: -0.65, // เอียงประมาณ 37 องศา
                      child: const Text(
                        "ใบรับรอง",
                        style: TextStyle(
                          fontSize: 72,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // ปุ่มดาวน์โหลด (เทาอ่อน ขอบมน)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFE9E9E9),
                    side: const BorderSide(color: Colors.black54, width: 1),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () {
                    // TODO: ใส่ลอจิกดาวน์โหลดไฟล์จริง
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("กำลังดาวน์โหลด...")),
                    );
                  },
                  child: const Text(
                    "ดาวน์โหลด",
                    style: TextStyle(color: Colors.black, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      backgroundColor: const Color(0xFFF7F7F7),
    );
  }
}
