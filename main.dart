import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'firebase_options.dart';
import 'face_detection_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Avoid creating the default Firebase app twice if the native Android
  // Firebase initializer has already registered it.
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  runApp(const SchoolAttendanceApp());
}

class SchoolAttendanceApp extends StatelessWidget {
  const SchoolAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AL JAFFER PUBLIC MIDDLE SCHOOL',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D47A1)),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0D47A1),
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
      ),
      home: const LoginScreen(),
    );
  }
}

// ==================== MODELS ====================
class Teacher {
  String id;
  String name, fatherName, cnic, mobile;
  String? photoBase64;
  bool isPresent;
  bool attendanceMarked;
  // Access Control & Login Fields
  bool canLogin;
  String loginPassword;
  String assignedClass; // 'All', 'Nursery', 'Prep', 'One'...'Eight'
  bool canMarkAttendance;
  bool canAddStudent;
  bool canEditStudent;
  bool canRemoveStudent;
  bool canSendSms;

  Teacher({
    required this.id,
    required this.name,
    required this.fatherName,
    required this.cnic,
    required this.mobile,
    this.photoBase64,
    this.isPresent = false,
    this.attendanceMarked = false,
    this.canLogin = false,
    this.loginPassword = '',
    this.assignedClass = 'All',
    this.canMarkAttendance = true,
    this.canAddStudent = false,
    this.canEditStudent = false,
    this.canRemoveStudent = false,
    this.canSendSms = true,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'fatherName': fatherName,
        'cnic': cnic,
        'mobile': mobile,
        'photoBase64': photoBase64,
        'isPresent': isPresent,
        'attendanceMarked': attendanceMarked,
        'canLogin': canLogin,
        'loginPassword': loginPassword,
        'assignedClass': assignedClass,
        'canMarkAttendance': canMarkAttendance,
        'canAddStudent': canAddStudent,
        'canEditStudent': canEditStudent,
        'canRemoveStudent': canRemoveStudent,
        'canSendSms': canSendSms,
      };

  factory Teacher.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return Teacher(
      id: doc.id,
      name: d['name'] ?? '',
      fatherName: d['fatherName'] ?? '',
      cnic: d['cnic'] ?? '',
      mobile: d['mobile'] ?? '',
      photoBase64: d['photoBase64'],
      isPresent: d['isPresent'] ?? false,
      attendanceMarked: d['attendanceMarked'] ?? d.containsKey('isPresent'),
      canLogin: d['canLogin'] ?? false,
      loginPassword: d['loginPassword'] ?? '',
      assignedClass: d['assignedClass'] ?? 'All',
      canMarkAttendance: d['canMarkAttendance'] ?? true,
      canAddStudent: d['canAddStudent'] ?? false,
      canEditStudent: d['canEditStudent'] ?? false,
      canRemoveStudent: d['canRemoveStudent'] ?? false,
      canSendSms: d['canSendSms'] ?? true,
    );
  }
}

class Student {
  String id;
  String regNo, name, fatherName, studentClass, bForm, mobile;
  String? photoBase64;
  bool isPresent;
  bool attendanceMarked;

  Student({
    required this.id,
    required this.regNo,
    required this.name,
    required this.fatherName,
    required this.studentClass,
    required this.bForm,
    required this.mobile,
    this.photoBase64,
    this.isPresent = false,
    this.attendanceMarked = false,
  });

  Map<String, dynamic> toMap() => {
        'regNo': regNo,
        'name': name,
        'fatherName': fatherName,
        'studentClass': studentClass,
        'bForm': bForm,
        'mobile': mobile,
        'photoBase64': photoBase64,
        'isPresent': isPresent,
        'attendanceMarked': attendanceMarked,
      };

  factory Student.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return Student(
      id: doc.id,
      regNo: d['regNo'] ?? '',
      name: d['name'] ?? '',
      fatherName: d['fatherName'] ?? '',
      studentClass: d['studentClass'] ?? 'Nursery',
      bForm: d['bForm'] ?? '',
      mobile: d['mobile'] ?? '',
      photoBase64: d['photoBase64'],
      isPresent: d['isPresent'] ?? false,
      attendanceMarked: d['attendanceMarked'] ?? d.containsKey('isPresent'),
    );
  }
}

// Attendance statistics for one period (Weekly / Monthly / Yearly)
class AttStat {
  int total = 0;
  int present = 0;
  int absent = 0;
  double get pct => total == 0 ? 0.0 : present * 100 / total;
}

// ==================== LOGIN SCREEN (ADMIN DEFAULT) ====================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool isAdminMode = true; // Default Admin Login
  final adminPinCtrl = TextEditingController();
  final teacherIdCtrl = TextEditingController();
  final teacherPassCtrl = TextEditingController();
  bool isLoading = false;

  Future<String> _getAdminPin() async {
    final doc = await FirebaseFirestore.instance.collection('settings').doc('config').get();
    if (doc.exists && doc.data() != null && doc.data()!['adminPin'] != null) {
      return doc.data()!['adminPin'].toString();
    }
    await FirebaseFirestore.instance.collection('settings').doc('config').set({'adminPin': '1234'}, SetOptions(merge: true));
    return '1234';
  }

  Future<void> _handleAdminLogin() async {
    if (isLoading) return;
    setState(() => isLoading = true);
    try {
      final savedPin = await _getAdminPin();
      if (!mounted) return;

      if (adminPinCtrl.text.trim() == savedPin) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen(isAdmin: true, currentTeacher: null)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ghalat Admin PIN.'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login nahi ho saka. Internet aur Firebase connection check karein.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _handleTeacherLogin() async {
    if (isLoading) return;
    final loginInput = teacherIdCtrl.text.trim();
    final passInput = teacherPassCtrl.text.trim();

    if (loginInput.isEmpty || passInput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mobile/CNIC aur Password darj karein')),
      );
      return;
    }

    setState(() => isLoading = true);
    try {
      final snap = await FirebaseFirestore.instance.collection('teachers').get();
      Teacher? matchedTeacher;

      for (final doc in snap.docs) {
        final teacher = Teacher.fromDoc(doc);
        if ((teacher.mobile == loginInput || teacher.cnic == loginInput) &&
            teacher.canLogin &&
            teacher.loginPassword == passInput) {
          matchedTeacher = teacher;
          break;
        }
      }

      if (!mounted) return;
      if (matchedTeacher != null) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => HomeScreen(isAdmin: false, currentTeacher: matchedTeacher),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Login fail. Admin se approved teacher credentials check karein.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Login nahi ho saka. Internet aur Firebase connection check karein.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    adminPinCtrl.dispose();
    teacherIdCtrl.dispose();
    teacherPassCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F8),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 6,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.school, size: 64, color: Color(0xFF0D47A1)),
                  const SizedBox(height: 10),
                  const Text(
                    'AL JAFFER PUBLIC MIDDLE SCHOOL',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                  ),
                  const Text('Online Cloud Attendance Portal', style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Admin Login'), icon: Icon(Icons.admin_panel_settings)),
                      ButtonSegment(value: false, label: Text('Teacher Login'), icon: Icon(Icons.person)),
                    ],
                    selected: {isAdminMode},
                    onSelectionChanged: (val) => setState(() => isAdminMode = val.first),
                  ),
                  const SizedBox(height: 20),
                  if (isAdminMode) ...[
                    TextField(
                      controller: adminPinCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Admin Security PIN',
                        prefixIcon: Icon(Icons.lock),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D47A1), foregroundColor: Colors.white),
                        onPressed: isLoading ? null : _handleAdminLogin,
                        child: isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('LOGIN AS ADMIN'),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: teacherIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Teacher Mobile Number ya CNIC',
                        prefixIcon: Icon(Icons.badge),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: teacherPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Teacher Password',
                        prefixIcon: Icon(Icons.vpn_key),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
                        onPressed: isLoading ? null : _handleTeacherLogin,
                        child: isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('LOGIN AS TEACHER'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==================== MAIN HOME SCREEN ====================
class HomeScreen extends StatefulWidget {
  final bool isAdmin;
  final Teacher? currentTeacher;

  const HomeScreen({super.key, required this.isAdmin, required this.currentTeacher});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<String> classesList = [
    'Nursery', 'Prep', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight'
  ];

  // Filters
  String selectedClassFilter = 'All';
  String studentSearchQuery = '';
  String studentSearchField = 'All';
  String teacherSearchQuery = '';
  String teacherSearchField = 'All';

  // Class Reports tab state
  String classReportClass = 'All';
  int classReportDays = 7; // 7 = Weekly, 30 = Monthly, 365 = Yearly
  Future<List<MapEntry<Student, AttStat>>>? _classReportFuture;

  String savedSmsTemplate =
      "Assalam-o-Alaikum, Aap ka bacha aaj AL JAFFER PUBLIC MIDDLE SCHOOL se ghair hazir (Absent) hai.";

  @override
  void initState() {
    super.initState();
    if (!widget.isAdmin && widget.currentTeacher != null && widget.currentTeacher!.assignedClass != 'All') {
      selectedClassFilter = widget.currentTeacher!.assignedClass;
    }
    _loadSmsTemplate();
  }

  Future<void> _loadSmsTemplate() async {
    final doc = await _db.collection('settings').doc('config').get();
    if (doc.exists && doc.data() != null && doc.data()!['smsTemplate'] != null) {
      setState(() => savedSmsTemplate = doc.data()!['smsTemplate']);
    }
  }

  // Permission Helpers
  bool get canAddStu => widget.isAdmin || (widget.currentTeacher?.canAddStudent ?? false);
  bool get canEditStu => widget.isAdmin || (widget.currentTeacher?.canEditStudent ?? false);
  bool get canRemoveStu => widget.isAdmin || (widget.currentTeacher?.canRemoveStudent ?? false);
  bool get canMarkAtt => widget.isAdmin || (widget.currentTeacher?.canMarkAttendance ?? false);
  bool get canSms => widget.isAdmin || (widget.currentTeacher?.canSendSms ?? false);

  // ==================== PIN VERIFICATION ====================
  Future<bool> _verifyAdminPin() async {
    final doc = await _db.collection('settings').doc('config').get();
    final currentPin = doc.data()?['adminPin']?.toString() ?? '1234';
    final pinCtrl = TextEditingController();
    bool verified = false;

    if (!mounted) return false;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Admin PIN Darj Karein'),
        content: TextField(
          controller: pinCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Security PIN', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (pinCtrl.text.trim() == currentPin) {
                verified = true;
                Navigator.pop(ctx);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ghalat PIN!'), backgroundColor: Colors.red),
                );
              }
            },
            child: const Text('Verify'),
          ),
        ],
      ),
    );
    return verified;
  }

  // ==================== IMAGE PICKER HELPER ====================
  Future<String?> _pickImageBase64() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 300, imageQuality: 60);
    if (picked != null) {
      final bytes = await File(picked.path).readAsBytes();
      return base64Encode(bytes);
    }
    return null;
  }

  Widget _buildAvatar(String? base64Str, IconData fallbackIcon) {
    if (base64Str != null && base64Str.isNotEmpty) {
      try {
        return CircleAvatar(backgroundImage: MemoryImage(base64Decode(base64Str)));
      } catch (_) {}
    }
    return CircleAvatar(child: Icon(fallbackIcon));
  }

  // ==================== CSV IMPORT ====================
  Future<void> _importTeachersCSV() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    if (result == null || result.files.single.path == null) return;
    final rows = const CsvToListConverter(shouldParseNumbers: false).convert(
      await File(result.files.single.path!).readAsString(),
    );
    for (final row in rows.skip(1)) {
      if (row.length < 4) continue;
      await _db.collection('teachers').add(Teacher(
        id: '', name: '${row[0]}'.trim(), fatherName: '${row[1]}'.trim(),
        cnic: '${row[2]}'.trim(), mobile: '${row[3]}'.trim(),
      ).toMap());
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teachers CSV Cloud par upload ho gayi!')),
      );
    }
  }

  Future<void> _importStudentsCSV() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    if (result == null || result.files.single.path == null) return;
    final rows = const CsvToListConverter(shouldParseNumbers: false).convert(
      await File(result.files.single.path!).readAsString(),
    );
    for (final row in rows.skip(1)) {
      if (row.length < 5) continue;
      await _db.collection('students').add(Student(
        id: '', regNo: '${row[0]}'.trim(), name: '${row[1]}'.trim(),
        fatherName: '${row[2]}'.trim(), studentClass: '${row[3]}'.trim(),
        bForm: row.length >= 6 ? '${row[4]}'.trim() : '',
        mobile: '${row.length >= 6 ? row[5] : row[4]}'.trim(),
      ).toMap());
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Students CSV Cloud par upload ho gayi!')),
      );
    }
  }

  // ==================== TEACHER ADD / EDIT / ACCESS CONTROL DIALOG ====================
  void _showTeacherDialog({Teacher? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final fatherCtrl = TextEditingController(text: existing?.fatherName ?? '');
    final cnicCtrl = TextEditingController(text: existing?.cnic ?? '');
    final mobileCtrl = TextEditingController(text: existing?.mobile ?? '');
    final passCtrl = TextEditingController(text: existing?.loginPassword ?? '');

    String? photoB64 = existing?.photoBase64;
    bool canLogin = existing?.canLogin ?? false;
    String assignedClass = existing?.assignedClass ?? 'All';
    bool canMarkAttendance = existing?.canMarkAttendance ?? true;
    bool canAddStudent = existing?.canAddStudent ?? false;
    bool canEditStudent = existing?.canEditStudent ?? false;
    bool canRemoveStudent = existing?.canRemoveStudent ?? false;
    bool canSendSms = existing?.canSendSms ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Add Teacher & Set Access' : 'Edit Teacher & Access'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final img = await _pickImageBase64();
                    if (img != null) setDlgState(() => photoB64 = img);
                  },
                  child: Column(
                    children: [
                      _buildAvatar(photoB64, Icons.camera_alt),
                      const Text('Tap to Add/Change Photo', style: TextStyle(fontSize: 12, color: Colors.blue)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Teacher Name')),
                TextField(controller: fatherCtrl, decoration: const InputDecoration(labelText: 'Father Name')),
                TextField(controller: cnicCtrl, decoration: const InputDecoration(labelText: 'ID Card Number (CNIC)')),
                TextField(controller: mobileCtrl, decoration: const InputDecoration(labelText: 'Mobile Number (Login ID)'), keyboardType: TextInputType.phone),
                const Divider(height: 24, thickness: 1),
                const Text('Teacher Login & Access Permissions', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow App Login'),
                  subtitle: const Text('On karein taake teacher login kar sake'),
                  value: canLogin,
                  onChanged: (val) => setDlgState(() => canLogin = val),
                ),
                if (canLogin) ...[
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Set Login Password', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: assignedClass,
                    decoration: const InputDecoration(labelText: 'Assigned Class Access'),
                    items: ['All', ...classesList].map((c) => DropdownMenuItem(value: c, child: Text('Class: $c'))).toList(),
                    onChanged: (val) => setDlgState(() => assignedClass = val!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Mark Attendance'),
                    value: canMarkAttendance,
                    onChanged: (v) => setDlgState(() => canMarkAttendance = v!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Add Student'),
                    value: canAddStudent,
                    onChanged: (v) => setDlgState(() => canAddStudent = v!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Edit Student'),
                    value: canEditStudent,
                    onChanged: (v) => setDlgState(() => canEditStudent = v!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Remove Student'),
                    value: canRemoveStudent,
                    onChanged: (v) => setDlgState(() => canRemoveStudent = v!),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow Call & Send SMS'),
                    value: canSendSms,
                    onChanged: (v) => setDlgState(() => canSendSms = v!),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final data = Teacher(
                  id: existing?.id ?? '',
                  name: nameCtrl.text.trim(),
                  fatherName: fatherCtrl.text.trim(),
                  cnic: cnicCtrl.text.trim(),
                  mobile: mobileCtrl.text.trim(),
                  photoBase64: photoB64,
                  isPresent: existing?.isPresent ?? false,
                  attendanceMarked: existing?.attendanceMarked ?? false,
                  canLogin: canLogin,
                  loginPassword: passCtrl.text.trim(),
                  assignedClass: assignedClass,
                  canMarkAttendance: canMarkAttendance,
                  canAddStudent: canAddStudent,
                  canEditStudent: canEditStudent,
                  canRemoveStudent: canRemoveStudent,
                  canSendSms: canSendSms,
                ).toMap();

                if (existing == null) {
                  await _db.collection('teachers').add(data);
                } else {
                  await _db.collection('teachers').doc(existing.id).update(data);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== STUDENT ADD / EDIT DIALOG ====================
  void _showStudentDialog({Student? existing}) {
    final regCtrl = TextEditingController(text: existing?.regNo ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final fatherCtrl = TextEditingController(text: existing?.fatherName ?? '');
    final bFormCtrl = TextEditingController(text: existing?.bForm ?? '');
    final mobileCtrl = TextEditingController(text: existing?.mobile ?? '');
    String selectedClass = existing?.studentClass ??
        ((!widget.isAdmin && widget.currentTeacher != null && widget.currentTeacher!.assignedClass != 'All')
            ? widget.currentTeacher!.assignedClass
            : classesList.first);
    String? photoB64 = existing?.photoBase64;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Add Student' : 'Edit Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    final img = await _pickImageBase64();
                    if (img != null) setDlgState(() => photoB64 = img);
                  },
                  child: Column(
                    children: [
                      _buildAvatar(photoB64, Icons.camera_alt),
                      const Text('Tap to Add/Change Photo', style: TextStyle(fontSize: 12, color: Colors.blue)),
                    ],
                  ),
                ),
                TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'Registration Number')),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Student Name')),
                TextField(controller: fatherCtrl, decoration: const InputDecoration(labelText: 'Father Name')),
                DropdownButtonFormField<String>(
                  value: classesList.contains(selectedClass) ? selectedClass : classesList.first,
                  items: classesList.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (val) => setDlgState(() => selectedClass = val!),
                  decoration: const InputDecoration(labelText: 'Class'),
                ),
                TextField(controller: bFormCtrl, decoration: const InputDecoration(labelText: 'B-Form / ID Card Number')),
                TextField(controller: mobileCtrl, decoration: const InputDecoration(labelText: 'Mobile Number'), keyboardType: TextInputType.phone),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final data = Student(
                  id: existing?.id ?? '',
                  regNo: regCtrl.text.trim(),
                  name: nameCtrl.text.trim(),
                  fatherName: fatherCtrl.text.trim(),
                  studentClass: selectedClass,
                  bForm: bFormCtrl.text.trim(),
                  mobile: mobileCtrl.text.trim(),
                  photoBase64: photoB64,
                  isPresent: existing?.isPresent ?? false,
                  attendanceMarked: existing?.attendanceMarked ?? false,
                ).toMap();

                if (existing == null) {
                  await _db.collection('students').add(data);
                } else {
                  await _db.collection('students').doc(existing.id).update(data);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== ARCHIVE / REMOVE & PERMANENT DELETE ====================
  Future<void> _removeTeacher(Teacher t) async {
    if (!await _verifyAdminPin()) return;
    final map = t.toMap();
    map['type'] = 'Teacher';
    map['removedAt'] = DateTime.now().toIso8601String();
    await _db.collection('archive').add(map);
    await _db.collection('teachers').doc(t.id).delete();
  }

  Future<void> _removeStudent(Student s) async {
    if (widget.isAdmin) {
      if (!await _verifyAdminPin()) return;
    }
    final map = s.toMap();
    map['type'] = 'Student';
    map['removedAt'] = DateTime.now().toIso8601String();
    await _db.collection('archive').add(map);
    await _db.collection('students').doc(s.id).delete();
  }

  // ==================== CALL & SMS ====================
  Future<void> _makeCall(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _sendSingleSMS(String phone, String msg) async {
    final uri = Uri(scheme: 'sms', path: phone, queryParameters: {'body': msg});
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  void _showCustomSmsDialog(Student s) {
    final ctrl = TextEditingController(text: savedSmsTemplate);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('SMS to ${s.name}'),
        content: TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(border: OutlineInputBorder())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _sendSingleSMS(s.mobile, ctrl.text);
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendBulkAbsentSMS(List<Student> students) async {
    final absentNumbers = students.where((s) => s.attendanceMarked && !s.isPresent && s.mobile.isNotEmpty).map((s) => s.mobile).toList();
    if (absentNumbers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Koi student absent nahi hai!')));
      return;
    }
    final uri = Uri.parse('sms:${absentNumbers.join(',')}?body=${Uri.encodeComponent(savedSmsTemplate)}');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  // Attendance is saved per person and per date, with a timestamp and source.
  Future<void> _setPersonAttendance({
    required String collection,
    required String personId,
    required bool present,
  }) async {
    final now = DateTime.now();
    final date = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final time = now.toIso8601String();
    final personRef = _db.collection(collection).doc(personId);
    final recordId = '${date}_${collection}_$personId';
    final batch = _db.batch();
    batch.update(personRef, {'isPresent': present, 'attendanceMarked': true, 'attendanceDate': date, 'attendanceTime': time});
    batch.set(_db.collection('attendance_records').doc(recordId), {
      'personId': personId,
      'personType': collection == 'students' ? 'Student' : 'Teacher',
      'date': date,
      'status': present ? 'Present' : 'Absent',
      'isPresent': present,
      'timestamp': time,
      'source': 'manual',
    });
    await batch.commit();
  }

  // ==================== SAVE COMBINED REPORT & EXPORT PDF/CSV ====================
  Future<void> _saveDailyCombinedReport() async {
    final tSnap = await _db.collection('teachers').get();
    final sSnap = await _db.collection('students').get();

    final teachersList = tSnap.docs.map((d) => Teacher.fromDoc(d)).toList();
    final studentsList = sSnap.docs.map((d) => Student.fromDoc(d)).toList();

    final today = DateTime.now().toIso8601String().split('T').first;
    final dailyRecords = await _db.collection('attendance_records').where('date', isEqualTo: today).get();
    final attendanceByKey = <String, Map<String, dynamic>>{};
    for (final record in dailyRecords.docs) {
      final r = record.data();
      attendanceByKey['${r['personType']}_${r['personId']}'] = r;
    }
    await _db.collection('attendance_reports').doc(today).set({
      'date': today,
      'teachersPresent': teachersList.where((t) => t.attendanceMarked && t.isPresent).length,
      'teachersAbsent': teachersList.where((t) => t.attendanceMarked && !t.isPresent).length,
      'teachersUnmarked': teachersList.where((t) => !t.attendanceMarked).length,
      'teachersTotal': teachersList.length,
      'studentsPresent': studentsList.where((s) => s.attendanceMarked && s.isPresent).length,
      'studentsAbsent': studentsList.where((s) => s.attendanceMarked && !s.isPresent).length,
      'studentsUnmarked': studentsList.where((s) => !s.attendanceMarked).length,
      'studentsTotal': studentsList.length,
      'students': studentsList.map((s) {
        final m = s.toMap();
        m['id'] = s.id; // history matching ke liye
        final attendance = attendanceByKey['Student_${s.id}'];
        m['attendanceTime'] = attendance?['timestamp'];
        m['attendanceStatus'] = attendance?['status'] ?? 'Unmarked';
        m.remove('photoBase64'); // Firestore 1MB limit se bachne ke liye
        return m;
      }).toList(),
      'teachers': teachersList.map((t) {
        final m = t.toMap();
        final attendance = attendanceByKey['Teacher_${t.id}'];
        m['attendanceTime'] = attendance?['timestamp'];
        m['attendanceStatus'] = attendance?['status'] ?? 'Unmarked';
        m.remove('photoBase64');
        m.remove('loginPassword'); // password report mein save nahi hona chahiye
        return m;
      }).toList(),
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Combined Report ($today) Cloud par Save Ho Gayi!')));
    }
  }

  // ==================== PDF HELPERS (LETTERHEAD / SIGNATURES / FOOTER) ====================
  String _todayStr() => DateTime.now().toIso8601String().split('T').first;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  String _periodLabel(int d) => d == 7 ? 'Weekly (7 Days)' : (d == 30 ? 'Monthly (30 Days)' : 'Yearly (365 Days)');

  String _csvCell(String v) =>
      (v.contains(',') || v.contains('"') || v.contains('\n')) ? '"${v.replaceAll('"', '""')}"' : v;

  pw.Widget _pdfLetterhead(String reportTitle) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Center(
          child: pw.Text(
            'AL JAFFER PUBLIC MIDDLE SCHOOL',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Center(child: pw.Text('Official Attendance Record', style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700))),
        pw.SizedBox(height: 6),
        pw.Container(height: 2, color: PdfColors.blue900),
        pw.SizedBox(height: 1.5),
        pw.Container(height: 0.6, color: PdfColors.blue900),
        pw.SizedBox(height: 8),
        pw.Center(
          child: pw.Text(
            reportTitle,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline),
          ),
        ),
      ],
    );
  }

  pw.Widget _pdfSignatures() {
    pw.Widget line(String label) => pw.Column(
          children: [
            pw.Container(width: 150, height: 0.8, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Text(label, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
          ],
        );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 50),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [line('Class Teacher Signature'), line('Principal Signature')],
      ),
    );
  }

  pw.Widget _pdfFooter(pw.Context ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      );

  pw.Widget _pdfSummaryBox(List<pw.Widget> children) => pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.blue900, width: 1)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: children),
      );

  // ==================== DAILY COMBINED REPORT: PDF ====================
  Future<void> _exportReportPDF(Map<String, dynamic> reportData) async {
    final pdf = pw.Document();
    final List<dynamic> stuList = List<dynamic>.from(reportData['students'] ?? []);
    stuList.sort((a, b) {
      final c = classesList.indexOf('${a['studentClass']}').compareTo(classesList.indexOf('${b['studentClass']}'));
      return c != 0 ? c : '${a['regNo']}'.compareTo('${b['regNo']}');
    });

    final int total = stuList.length;
    final int present = stuList.where((s) => (s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')) == 'Present').length;
    final int absent = stuList.where((s) => (s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')) == 'Absent').length;
    final int unmarked = total - present - absent;
    final double pct = total == 0 ? 0.0 : present * 100 / total;

    // Class-wise summary
    final classRows = <List<String>>[];
    for (final c in classesList) {
      final inClass = stuList.where((s) => s['studentClass'] == c).toList();
      if (inClass.isEmpty) continue;
      final p = inClass.where((s) => (s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')) == 'Present').length;
      final a = inClass.where((s) => (s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')) == 'Absent').length;
      final u = inClass.length - p - a;
      classRows.add([c, '${inClass.length}', '$p', '$a', '$u']);
    }

    int sr = 0;
    final tableData = stuList.map((s) {
      sr++;
      return [
        '$sr',
        '${s['regNo'] ?? ''}',
        '${s['name'] ?? ''}',
        '${s['fatherName'] ?? ''}',
        '${s['studentClass'] ?? ''}',
        '${s['bForm'] ?? ''}',
        '${s['mobile'] ?? ''}',
        '${s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')}',
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: _pdfFooter,
        build: (ctx) => [
          _pdfLetterhead('Daily Attendance Report'),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Date: ${reportData['date']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text('Printed on: ${_todayStr()}', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ],
          ),
          pw.SizedBox(height: 8),
          _pdfSummaryBox([
            pw.Text('CLASS SUMMARY', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
            pw.SizedBox(height: 4),
            pw.Text('Teachers Present: ${reportData['teachersPresent']}/${reportData['teachersTotal']}'),
            pw.Text('Students: Total $total   |   Present $present   |   Absent $absent   |   Unmarked $unmarked   |   Marked attendance ${pct.toStringAsFixed(1)}%'),
            if (classRows.isNotEmpty) ...[
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: ['Class', 'Total', 'Present', 'Absent', 'Unmarked'],
                data: classRows,
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
                cellStyle: pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
                cellAlignment: pw.Alignment.center,
              ),
            ],
          ]),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: ['Sr#', 'Reg No', 'Student Name', 'Father Name', 'Class', 'B-Form', 'Mobile', 'Status'],
            data: tableData,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: pw.TextStyle(fontSize: 8.5),
            cellAlignment: pw.Alignment.centerLeft,
            columnWidths: {
              0: const pw.FixedColumnWidth(24),
              1: const pw.FixedColumnWidth(46),
              2: const pw.FlexColumnWidth(2),
              3: const pw.FlexColumnWidth(2),
              4: const pw.FixedColumnWidth(38),
              5: const pw.FixedColumnWidth(80),
              6: const pw.FixedColumnWidth(68),
              7: const pw.FixedColumnWidth(44),
            },
          ),
          _pdfSignatures(),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  // ==================== DAILY COMBINED REPORT: CSV ====================
  Future<void> _exportReportCSV(Map<String, dynamic> reportData) async {
    final List<dynamic> stuList = reportData['students'] ?? [];
    final buffer = StringBuffer();
    buffer.writeln('Sr#,Reg No,Student Name,Father Name,Class,B-Form,Mobile,Status');
    int sr = 0;
    for (var s in stuList) {
      sr++;
      buffer.writeln([
        '$sr',
        _csvCell('${s['regNo'] ?? ''}'),
        _csvCell('${s['name'] ?? ''}'),
        _csvCell('${s['fatherName'] ?? ''}'),
        _csvCell('${s['studentClass'] ?? ''}'),
        _csvCell('${s['bForm'] ?? ''}'),
        _csvCell('${s['mobile'] ?? ''}'),
        '${s['attendanceStatus'] ?? (s['isPresent'] == true ? 'Present' : 'Absent')}',
      ].join(','));
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/Attendance_${reportData['date']}.csv');
    await file.writeAsString(buffer.toString());
    await Printing.sharePdf(bytes: await file.readAsBytes(), filename: 'Attendance_${reportData['date']}.csv');
  }

  // ==================== ATTENDANCE HISTORY (WEEKLY / MONTHLY / YEARLY) ====================
  static const List<int> _periodDays = [7, 30, 365];

  /// Saved daily reports (attendance_reports) se har student ke liye
  /// diye gaye periods (days) ki Total / Present / Absent nikalta hai.
  Future<Map<String, Map<int, AttStat>>> _loadAttendanceStats(List<Student> students, List<int> periods) async {
    final maxDays = periods.reduce((a, b) => a > b ? a : b);
    final today = _dateOnly(DateTime.now());
    final cutoff = today.subtract(Duration(days: maxDays - 1));
    final cutoffStr = cutoff.toIso8601String().split('T').first;

    final snap = await _db.collection('attendance_reports').where('date', isGreaterThanOrEqualTo: cutoffStr).get();

    final result = <String, Map<int, AttStat>>{
      for (final s in students) s.id: {for (final p in periods) p: AttStat()},
    };

    for (final doc in snap.docs) {
      final data = doc.data();
      final d = DateTime.tryParse('${data['date']}');
      if (d == null) continue;
      final diff = today.difference(_dateOnly(d)).inDays;
      if (diff < 0) continue;

      final List<dynamic> list = data['students'] ?? [];
      final byId = <String, dynamic>{};
      final byReg = <String, dynamic>{};
      for (final e in list) {
        if (e is! Map) continue;
        final id = '${e['id'] ?? ''}';
        if (id.isNotEmpty) byId[id] = e;
        final reg = '${e['regNo'] ?? ''}';
        if (reg.isNotEmpty) byReg[reg] = e;
      }

      for (final s in students) {
        final e = byId[s.id] ?? (s.regNo.isNotEmpty ? byReg[s.regNo] : null);
        if (e == null) continue;
        if (e['attendanceMarked'] == false) continue;
        final isPresent = e['isPresent'] == true;
        for (final p in periods) {
          if (diff < p) {
            final st = result[s.id]![p]!;
            st.total++;
            if (isPresent) {
              st.present++;
            } else {
              st.absent++;
            }
          }
        }
      }
    }
    return result;
  }

  // ==================== INDIVIDUAL STUDENT REPORT ====================
  Future<void> _showStudentReportDialog(Student s) async {
    Map<int, AttStat> stats;
    try {
      final all = await _loadAttendanceStats([s], _periodDays);
      stats = all[s.id]!;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report load nahi ho saki: $e'), backgroundColor: Colors.red),
        );
      }
      return;
    }
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.name} - Attendance Report'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reg No: ${s.regNo}   |   Class: ${s.studentClass}'),
              Text('Father: ${s.fatherName}'),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: 16,
                  headingRowHeight: 38,
                  columns: const [
                    DataColumn(label: Text('Period')),
                    DataColumn(label: Text('Total'), numeric: true),
                    DataColumn(label: Text('Present'), numeric: true),
                    DataColumn(label: Text('Absent'), numeric: true),
                    DataColumn(label: Text('%'), numeric: true),
                  ],
                  rows: _periodDays.map((d) {
                    final st = stats[d]!;
                    return DataRow(cells: [
                      DataCell(Text(_periodLabel(d))),
                      DataCell(Text('${st.total}')),
                      DataCell(Text('${st.present}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold))),
                      DataCell(Text('${st.absent}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
                      DataCell(Text('${st.pct.toStringAsFixed(1)}%',
                          style: TextStyle(fontWeight: FontWeight.bold, color: st.pct >= 75 ? Colors.green : Colors.red))),
                    ]);
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "Note: Sirf wo din ginay gaye hain jin din 'Save Today's Combined Attendance' dabaya gaya.",
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => _exportStudentReportPDF(s, stats),
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('PDF / Print'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportStudentReportPDF(Student s, Map<int, AttStat> stats) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: _pdfFooter,
        build: (ctx) => [
          _pdfLetterhead('Student Attendance Report'),
          pw.SizedBox(height: 8),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Date: ${_todayStr()}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 8),
          _pdfSummaryBox([
            pw.Text('STUDENT DETAILS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
            pw.SizedBox(height: 4),
            pw.Text('Name: ${s.name}'),
            pw.Text('Father Name: ${s.fatherName}'),
            pw.Text('Reg No: ${s.regNo}   |   Class: ${s.studentClass}'),
            pw.Text('B-Form: ${s.bForm}   |   Mobile: ${s.mobile}'),
          ]),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['Period', 'Total Days', 'Present', 'Absent', 'Attendance %'],
            data: _periodDays.map((d) {
              final st = stats[d]!;
              return [_periodLabel(d), '${st.total}', '${st.present}', '${st.absent}', '${st.pct.toStringAsFixed(1)}%'];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.center,
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            "Note: Total Days = wo din jin ki attendance save ki gayi.",
            style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          _pdfSignatures(),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  // ==================== CLASS-WISE REPORT (WEEKLY / MONTHLY / YEARLY) ====================
  Future<List<MapEntry<Student, AttStat>>> _loadClassReport() async {
    final sSnap = await _db.collection('students').get();
    final students = sSnap.docs
        .map((d) => Student.fromDoc(d))
        .where((s) => classReportClass == 'All' || s.studentClass == classReportClass)
        .toList();
    students.sort((a, b) {
      final c = classesList.indexOf(a.studentClass).compareTo(classesList.indexOf(b.studentClass));
      return c != 0 ? c : a.regNo.compareTo(b.regNo);
    });
    final stats = await _loadAttendanceStats(students, [classReportDays]);
    return students.map((s) => MapEntry(s, stats[s.id]![classReportDays]!)).toList();
  }

  double _avgPct(List<MapEntry<Student, AttStat>> rows) {
    final t = rows.fold<int>(0, (a, e) => a + e.value.total);
    final p = rows.fold<int>(0, (a, e) => a + e.value.present);
    return t == 0 ? 0.0 : p * 100 / t;
  }

  Widget _buildClassReportsTab() {
    _classReportFuture ??= _loadClassReport();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: classReportClass,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Class', border: OutlineInputBorder()),
                  items: ['All', ...classesList].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() {
                    classReportClass = v!;
                    _classReportFuture = _loadClassReport();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: classReportDays,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Duration', border: OutlineInputBorder()),
                  items: _periodDays
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Text(d == 7 ? 'Weekly - 7 Days' : (d == 30 ? 'Monthly - 30 Days' : 'Yearly - 365 Days'),
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    classReportDays = v!;
                    _classReportFuture = _loadClassReport();
                  }),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _classReportFuture = _loadClassReport()),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<MapEntry<Student, AttStat>>>(
            future: _classReportFuture,
            builder: (ctx, snap) {
              if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final rows = snap.data!;
              if (rows.isEmpty) return const Center(child: Text('Is class mein koi student nahi hai.'));

              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    color: Colors.blue.shade50,
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Text('Students: ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('Avg Attendance: ${_avgPct(rows).toStringAsFixed(1)}%',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                          onPressed: () => _exportClassReportPDF(rows),
                          icon: const Icon(Icons.picture_as_pdf),
                          label: const Text('Export PDF'),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                          onPressed: () => _exportClassReportCSV(rows),
                          icon: const Icon(Icons.table_chart),
                          label: const Text('Export CSV'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columnSpacing: 14,
                          headingRowHeight: 40,
                          headingRowColor: WidgetStatePropertyAll(Colors.blue.shade100),
                          columns: const [
                            DataColumn(label: Text('Sr#')),
                            DataColumn(label: Text('Reg No')),
                            DataColumn(label: Text('Student Name')),
                            DataColumn(label: Text('Father Name')),
                            DataColumn(label: Text('Class')),
                            DataColumn(label: Text('Total'), numeric: true),
                            DataColumn(label: Text('Present'), numeric: true),
                            DataColumn(label: Text('Absent'), numeric: true),
                            DataColumn(label: Text('%'), numeric: true),
                          ],
                          rows: List.generate(rows.length, (i) {
                            final s = rows[i].key;
                            final st = rows[i].value;
                            return DataRow(cells: [
                              DataCell(Text('${i + 1}')),
                              DataCell(Text(s.regNo)),
                              DataCell(Text(s.name)),
                              DataCell(Text(s.fatherName)),
                              DataCell(Text(s.studentClass)),
                              DataCell(Text('${st.total}')),
                              DataCell(Text('${st.present}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold))),
                              DataCell(Text('${st.absent}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
                              DataCell(Text('${st.pct.toStringAsFixed(1)}%',
                                  style: TextStyle(fontWeight: FontWeight.bold, color: st.pct >= 75 ? Colors.green : Colors.red))),
                            ]);
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _exportClassReportPDF(List<MapEntry<Student, AttStat>> rows) async {
    final pdf = pw.Document();
    final today = _dateOnly(DateTime.now());
    final fromStr = today.subtract(Duration(days: classReportDays - 1)).toIso8601String().split('T').first;
    final classLabel = classReportClass == 'All' ? 'All Classes' : 'Class $classReportClass';
    final sumTotal = rows.fold<int>(0, (a, e) => a + e.value.total);
    final sumPresent = rows.fold<int>(0, (a, e) => a + e.value.present);
    final sumAbsent = rows.fold<int>(0, (a, e) => a + e.value.absent);

    final tableData = List.generate(rows.length, (i) {
      final s = rows[i].key;
      final st = rows[i].value;
      return [
        '${i + 1}',
        s.regNo,
        s.name,
        s.fatherName,
        s.studentClass,
        '${st.total}',
        '${st.present}',
        '${st.absent}',
        '${st.pct.toStringAsFixed(1)}%',
      ];
    });

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: _pdfFooter,
        build: (ctx) => [
          _pdfLetterhead('${_periodLabel(classReportDays)} Class Attendance Report'),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Date: ${_todayStr()}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text('Period: $fromStr to ${_todayStr()}', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ],
          ),
          pw.SizedBox(height: 8),
          _pdfSummaryBox([
            pw.Text('CLASS SUMMARY', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
            pw.SizedBox(height: 4),
            pw.Text('Class: $classLabel   |   Students: ${rows.length}'),
            pw.Text('Total Records: $sumTotal   |   Present: $sumPresent   |   Absent: $sumAbsent   |   Average Attendance: ${_avgPct(rows).toStringAsFixed(1)}%'),
          ]),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: ['Sr#', 'Reg No', 'Student Name', 'Father Name', 'Class', 'Total', 'Present', 'Absent', '%'],
            data: tableData,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            cellStyle: pw.TextStyle(fontSize: 8.5),
            cellAlignment: pw.Alignment.centerLeft,
            columnWidths: {
              0: const pw.FixedColumnWidth(24),
              1: const pw.FixedColumnWidth(46),
              2: const pw.FlexColumnWidth(2),
              3: const pw.FlexColumnWidth(2),
              4: const pw.FixedColumnWidth(38),
              5: const pw.FixedColumnWidth(34),
              6: const pw.FixedColumnWidth(40),
              7: const pw.FixedColumnWidth(38),
              8: const pw.FixedColumnWidth(40),
            },
          ),
          _pdfSignatures(),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  Future<void> _exportClassReportCSV(List<MapEntry<Student, AttStat>> rows) async {
    final buffer = StringBuffer();
    buffer.writeln('Sr#,Reg No,Student Name,Father Name,Class,Total,Present,Absent,Percentage');
    for (int i = 0; i < rows.length; i++) {
      final s = rows[i].key;
      final st = rows[i].value;
      buffer.writeln([
        '${i + 1}',
        _csvCell(s.regNo),
        _csvCell(s.name),
        _csvCell(s.fatherName),
        _csvCell(s.studentClass),
        '${st.total}',
        '${st.present}',
        '${st.absent}',
        st.pct.toStringAsFixed(1),
      ].join(','));
    }
    final label = classReportClass == 'All' ? 'AllClasses' : 'Class_$classReportClass';
    final fileName = 'ClassReport_${label}_${classReportDays}days_${_todayStr()}.csv';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(buffer.toString());
    await Printing.sharePdf(bytes: await file.readAsBytes(), filename: fileName);
  }

  // ==================== BUILD TABS ====================
  @override
  Widget build(BuildContext context) {
    final List<Widget> tabs = [];
    final List<BottomNavigationBarItem> navItems = [];

    // 1. TEACHERS TAB (Admin Only)
    if (widget.isAdmin) {
      tabs.add(_buildTeachersTab());
      navItems.add(const BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Teachers'));
    }

    // 2. STUDENTS TAB (Admin + Approved Teachers)
    tabs.add(_buildStudentsTab());
    navItems.add(const BottomNavigationBarItem(icon: Icon(Icons.school), label: 'Students'));

    // 3. FACE DETECTION (Admin + signed-in teachers)
    tabs.add(const FaceDetectionScreen());
    navItems.add(const BottomNavigationBarItem(icon: Icon(Icons.face_retouching_natural), label: 'Face Scan'));

    // 3. REPORTS TAB (Admin Only)
    if (widget.isAdmin) {
      tabs.add(_buildReportsTab());
      navItems.add(const BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: 'Reports'));
    }

    // 4. SETTINGS TAB (Admin Only)
    if (widget.isAdmin) {
      tabs.add(_buildSettingsTab());
      navItems.add(const BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'));
    }

    if (_selectedIndex >= tabs.length) _selectedIndex = 0;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            const Text('AL JAFFER PUBLIC MIDDLE SCHOOL', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Text(
              widget.isAdmin ? 'Admin Portal (Full Access)' : 'Teacher: ${widget.currentTeacher?.name} (${widget.currentTeacher?.assignedClass})',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
          ),
        ],
      ),
      body: tabs[_selectedIndex],
      bottomNavigationBar: navItems.length > 1
          ? BottomNavigationBar(
              currentIndex: _selectedIndex,
              type: BottomNavigationBarType.fixed,
              onTap: (i) => setState(() => _selectedIndex = i),
              items: navItems,
            )
          : null,
    );
  }

  // ==================== TAB 1: TEACHERS (ADMIN) ====================
  Widget _buildTeachersTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('teachers').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final allTeachers = snapshot.data!.docs.map((d) => Teacher.fromDoc(d)).toList();

        final filtered = allTeachers.where((t) {
          if (teacherSearchQuery.isEmpty) return true;
          final q = teacherSearchQuery.toLowerCase();
          if (teacherSearchField == 'Name') return t.name.toLowerCase().contains(q) || t.fatherName.toLowerCase().contains(q);
          if (teacherSearchField == 'CNIC') return t.cnic.toLowerCase().contains(q);
          if (teacherSearchField == 'Mobile') return t.mobile.toLowerCase().contains(q);
          return t.name.toLowerCase().contains(q) || t.cnic.toLowerCase().contains(q) || t.mobile.toLowerCase().contains(q);
        }).toList();

        return Column(
          children: [
            Container(
              color: Colors.blue.shade50,
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text('Total: ${allTeachers.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Present: ${allTeachers.where((t) => t.attendanceMarked && t.isPresent).length}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                  Text('Absent: ${allTeachers.where((t) => t.attendanceMarked && !t.isPresent).length}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                  Text('Unmarked: ${allTeachers.where((t) => !t.attendanceMarked).length}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search Teacher...',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => teacherSearchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: teacherSearchField,
                      isDense: true,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: ['All', 'Name', 'CNIC', 'Mobile'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (v) => setState(() => teacherSearchField = v!),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(onPressed: () => _showTeacherDialog(), icon: const Icon(Icons.add), label: const Text('Add Teacher')),
                ElevatedButton.icon(onPressed: _importTeachersCSV, icon: const Icon(Icons.upload_file), label: const Text('Upload CSV')),
              ],
            ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (ctx, i) {
                  final t = filtered[i];
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: ListTile(
                      leading: _buildAvatar(t.photoBase64, Icons.person),
                      title: Text('${t.name} (S/O ${t.fatherName})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        'CNIC: ${t.cnic} | Mob: ${t.mobile}\nLogin: ${t.canLogin ? "Active (${t.assignedClass})" : "Disabled"}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(spacing: 4, children: [
                            ChoiceChip(
                              label: const Text('P'),
                              selected: t.attendanceMarked && t.isPresent,
                              selectedColor: Colors.green.shade200,
                              onSelected: (_) => _setPersonAttendance(collection: 'teachers', personId: t.id, present: true),
                            ),
                            ChoiceChip(
                              label: const Text('A'),
                              selected: t.attendanceMarked && !t.isPresent,
                              selectedColor: Colors.red.shade100,
                              onSelected: (_) => _setPersonAttendance(collection: 'teachers', personId: t.id, present: false),
                            ),
                          ]),
                          IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => _showTeacherDialog(existing: t)),
                          IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _removeTeacher(t)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ==================== TAB 2: STUDENTS ====================
  Widget _buildStudentsTab() {
    final bool classLocked = !widget.isAdmin && widget.currentTeacher != null && widget.currentTeacher!.assignedClass != 'All';

    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('students').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final allStudents = snapshot.data!.docs.map((d) => Student.fromDoc(d)).toList();

        final filtered = allStudents.where((s) {
          if (selectedClassFilter != 'All' && s.studentClass != selectedClassFilter) return false;
          if (studentSearchQuery.isEmpty) return true;
          final q = studentSearchQuery.toLowerCase();
          if (studentSearchField == 'Reg No') return s.regNo.toLowerCase().contains(q);
          if (studentSearchField == 'Name') return s.name.toLowerCase().contains(q) || s.fatherName.toLowerCase().contains(q);
          if (studentSearchField == 'B-Form') return s.bForm.toLowerCase().contains(q);
          return s.regNo.toLowerCase().contains(q) || s.name.toLowerCase().contains(q) || s.bForm.toLowerCase().contains(q);
        }).toList();

        return Column(
          children: [
            Container(
              color: Colors.teal.shade50,
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Text('Showing: ${filtered.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Present: ${filtered.where((s) => s.attendanceMarked && s.isPresent).length}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                  Text('Absent: ${filtered.where((s) => s.attendanceMarked && !s.isPresent).length}', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                  Text('Unmarked: ${filtered.where((s) => !s.attendanceMarked).length}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search Reg, Name, B-Form...',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => studentSearchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: studentSearchField,
                      isDense: true,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: ['All', 'Reg No', 'Name', 'B-Form'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                      onChanged: (v) => setState(() => studentSearchField = v!),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: selectedClassFilter,
                      isDense: true,
                      decoration: const InputDecoration(labelText: 'Class Filter', border: OutlineInputBorder()),
                      items: (classLocked ? [widget.currentTeacher!.assignedClass] : ['All', ...classesList])
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: classLocked ? null : (v) => setState(() => selectedClassFilter = v!),
                    ),
                  ),
                  if (canAddStu) ...[
                    const SizedBox(width: 6),
                    ElevatedButton.icon(onPressed: () => _showStudentDialog(), icon: const Icon(Icons.add), label: const Text('Add')),
                  ],
                  if (widget.isAdmin) ...[
                    const SizedBox(width: 6),
                    ElevatedButton.icon(onPressed: _importStudentsCSV, icon: const Icon(Icons.upload_file), label: const Text('CSV')),
                  ],
                ],
              ),
            ),
            if (canSms)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade50, foregroundColor: Colors.red),
                  onPressed: () => _sendBulkAbsentSMS(filtered),
                  icon: const Icon(Icons.send),
                  label: const Text('Send Bulk SMS to All Absent'),
                ),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (ctx, i) {
                  final s = filtered[i];
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Column(
                      children: [
                        ListTile(
                          leading: _buildAvatar(s.photoBase64, Icons.school),
                          title: Text('${s.regNo} - ${s.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('Father: ${s.fatherName} | Class: ${s.studentClass}\nB-Form: ${s.bForm} | Mob: ${s.mobile} • ${s.attendanceMarked ? (s.isPresent ? "Present" : "Absent") : "Not marked"}'),
                          trailing: Wrap(spacing: 4, children: [
                            ChoiceChip(
                              label: const Text('P'),
                              selected: s.attendanceMarked && s.isPresent,
                              selectedColor: Colors.green.shade200,
                              onSelected: canMarkAtt ? (_) => _setPersonAttendance(collection: 'students', personId: s.id, present: true) : null,
                            ),
                            ChoiceChip(
                              label: const Text('A'),
                              selected: s.attendanceMarked && !s.isPresent,
                              selectedColor: Colors.red.shade100,
                              onSelected: canMarkAtt ? (_) => _setPersonAttendance(collection: 'students', personId: s.id, present: false) : null,
                            ),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              IconButton(
                                tooltip: 'Attendance Report (Weekly / Monthly / Yearly)',
                                icon: const Icon(Icons.bar_chart, color: Colors.blue, size: 22),
                                onPressed: () => _showStudentReportDialog(s),
                              ),
                              if (s.attendanceMarked && !s.isPresent && canSms) ...[
                                TextButton.icon(onPressed: () => _makeCall(s.mobile), icon: const Icon(Icons.call, color: Colors.green, size: 18), label: const Text('Call')),
                                TextButton.icon(onPressed: () => _showCustomSmsDialog(s), icon: const Icon(Icons.sms, color: Colors.blue, size: 18), label: const Text('SMS')),
                              ],
                              if (canEditStu)
                                IconButton(icon: const Icon(Icons.edit, color: Colors.orange, size: 20), onPressed: () => _showStudentDialog(existing: s)),
                              if (canRemoveStu)
                                IconButton(icon: const Icon(Icons.delete, color: Colors.red, size: 20), onPressed: () => _removeStudent(s)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ==================== TAB 3: COMBINED REPORTS & ARCHIVE (ADMIN) ====================
  Widget _buildReportsTab() {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Combined Reports'),
              Tab(text: 'Removed / Archive'),
              Tab(text: 'Class Reports'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Sub-tab 1: Daily Reports
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D47A1), foregroundColor: Colors.white),
                        onPressed: _saveDailyCombinedReport,
                        icon: const Icon(Icons.cloud_upload),
                        label: const Text("Save Today's Combined Attendance"),
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _db.collection('attendance_reports').orderBy('date', descending: true).snapshots(),
                        builder: (ctx, snap) {
                          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                          final docs = snap.data!.docs;
                          return ListView.builder(
                            itemCount: docs.length,
                            itemBuilder: (c, i) {
                              final data = docs[i].data() as Map<String, dynamic>;
                              return Card(
                                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                child: ListTile(
                                  title: Text('Date: ${data['date']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text(
                                      'Teachers: ${data['teachersPresent']}/${data['teachersTotal']} | Students: ${data['studentsPresent']}/${data['studentsTotal']} (Absent: ${data['studentsAbsent']})'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(icon: const Icon(Icons.picture_as_pdf, color: Colors.red), onPressed: () => _exportReportPDF(data)),
                                      IconButton(icon: const Icon(Icons.table_chart, color: Colors.green), onPressed: () => _exportReportCSV(data)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
                // Sub-tab 2: Archive
                StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('archive').snapshots(),
                  builder: (ctx, snap) {
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final docs = snap.data!.docs;
                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (c, i) {
                        final d = docs[i].data() as Map<String, dynamic>;
                        return Card(
                          child: ListTile(
                            title: Text('${d['name']} (${d['type']})'),
                            subtitle: Text('Father: ${d['fatherName']} | Mob: ${d['mobile']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_forever, color: Colors.red),
                              onPressed: () async {
                                if (await _verifyAdminPin()) {
                                  await _db.collection('archive').doc(docs[i].id).delete();
                                }
                              },
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                // Sub-tab 3: Class-wise Weekly / Monthly / Yearly Reports
                _buildClassReportsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Camera entries are configurable in Firestore; credentials should be protected
  // with strict Firestore rules and ideally moved to a trusted backend in production.
  Widget _buildCameraManagementSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('IP Camera Management', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 4),
        const Text('Add/edit cameras and test whether their network port is reachable. This test does not verify video or face recognition.', style: TextStyle(fontSize: 12)),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton.icon(
            onPressed: () => _showCameraDialog(),
            icon: const Icon(Icons.add_a_photo),
            label: const Text('Add IP Camera'),
          ),
        ),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _db.collection('camera_configs').orderBy('name').snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return Text('Camera list error: ${snapshot.error}');
            if (!snapshot.hasData) return const LinearProgressIndicator();
            if (snapshot.data!.docs.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('No cameras configured yet.'));
            return Column(
              children: snapshot.data!.docs.map((doc) {
                final d = doc.data();
                final enabled = d['enabled'] == true;
                return Card(
                  child: ListTile(
                    leading: Icon(Icons.videocam, color: enabled ? Colors.green : Colors.grey),
                    title: Text('${d['name'] ?? 'Camera'} (${d['brand'] ?? 'Generic'})'),
                    subtitle: Text('${d['host'] ?? ''}:${d['port'] ?? 554} • ${d['location'] ?? 'No location'}\n${enabled ? 'Enabled' : 'Disabled'}'),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        if (action == 'edit') await _showCameraDialog(id: doc.id, existing: d);
                        if (action == 'toggle') await doc.reference.update({'enabled': !enabled});
                        if (action == 'test') await _testCameraConnection(d);
                        if (action == 'delete') {
                          final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                            title: const Text('Delete camera?'),
                            content: Text('Remove ${d['name'] ?? 'this camera'} from settings?'),
                            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
                          ));
                          if (yes == true) await doc.reference.delete();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'test', child: Text('Test network port')),
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'toggle', child: Text('Enable / Disable')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Future<void> _showCameraDialog({String? id, Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: '${existing?['name'] ?? ''}');
    final brand = TextEditingController(text: '${existing?['brand'] ?? ''}');
    final host = TextEditingController(text: '${existing?['host'] ?? ''}');
    final port = TextEditingController(text: '${existing?['port'] ?? 554}');
    final username = TextEditingController(text: '${existing?['username'] ?? ''}');
    final password = TextEditingController(text: '${existing?['password'] ?? ''}');
    final stream = TextEditingController(text: '${existing?['streamUrl'] ?? ''}');
    final location = TextEditingController(text: '${existing?['location'] ?? ''}');
    bool enabled = existing?['enabled'] != false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDlgState) => AlertDialog(
        title: Text(id == null ? 'Add IP Camera' : 'Edit IP Camera'),
        content: SizedBox(width: 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Camera name *')),
          TextField(controller: brand, decoration: const InputDecoration(labelText: 'Brand / Model (Hikvision, Dahua, TP-Link, etc.)')),
          TextField(controller: host, decoration: const InputDecoration(labelText: 'IP address / host *')),
          TextField(controller: port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'RTSP / service port (default 554)')),
          TextField(controller: username, decoration: const InputDecoration(labelText: 'Username')),
          TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
          TextField(controller: stream, maxLines: 2, decoration: const InputDecoration(labelText: 'RTSP URL (optional)')),
          TextField(controller: location, decoration: const InputDecoration(labelText: 'Classroom / location')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Camera enabled'), value: enabled, onChanged: (v) => setDlgState(() => enabled = v)),
          const Text('Security: camera credentials are stored in this Firestore document. Restrict camera_configs read/write access to administrators; do not expose this collection to teacher accounts.', style: TextStyle(fontSize: 11, color: Colors.deepOrange)),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () async {
            final p = int.tryParse(port.text.trim());
            if (name.text.trim().isEmpty || host.text.trim().isEmpty || p == null || p < 1 || p > 65535) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter camera name, valid host and port.')));
              return;
            }
            final data = <String, dynamic>{
              'name': name.text.trim(), 'brand': brand.text.trim(), 'host': host.text.trim(), 'port': p,
              'username': username.text.trim(), 'password': password.text, 'streamUrl': stream.text.trim(),
              'location': location.text.trim(), 'enabled': enabled, 'updatedAt': FieldValue.serverTimestamp(),
            };
            if (id == null) { data['createdAt'] = FieldValue.serverTimestamp(); await _db.collection('camera_configs').add(data); }
            else { await _db.collection('camera_configs').doc(id).set(data, SetOptions(merge: true)); }
            if (ctx.mounted) Navigator.pop(ctx);
          }, child: const Text('Save camera')),
        ],
      )),
    );
  }

  Future<void> _testCameraConnection(Map<String, dynamic> camera) async {
    final host = '${camera['host'] ?? ''}'.trim();
    final port = (camera['port'] is int) ? camera['port'] as int : int.tryParse('${camera['port']}') ?? 554;
    try {
      final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 4));
      socket.destroy();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Network port reachable: $host:$port. Video stream and login not yet verified.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not reach $host:$port: $e'), backgroundColor: Colors.red));
    }
  }

  // ==================== TAB 4: SETTINGS & PIN CONTROL (ADMIN) ====================
  Widget _buildSettingsTab() {
    final smsCtrl = TextEditingController(text: savedSmsTemplate);
    final newPinCtrl = TextEditingController();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Default Absent SMS Template', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          TextField(controller: smsCtrl, maxLines: 3, decoration: const InputDecoration(border: OutlineInputBorder())),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () async {
              savedSmsTemplate = smsCtrl.text;
              await _db.collection('settings').doc('config').set({'smsTemplate': savedSmsTemplate}, SetOptions(merge: true));
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('SMS Template Saved!')));
            },
            child: const Text('Save SMS Template'),
          ),
          const Divider(height: 32),
          const Text('Change Admin Security PIN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          TextField(
            controller: newPinCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'New Admin PIN', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () async {
              if (newPinCtrl.text.trim().length < 4) return;
              if (await _verifyAdminPin()) {
                await _db.collection('settings').doc('config').set({'adminPin': newPinCtrl.text.trim()}, SetOptions(merge: true));
                newPinCtrl.clear();
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Admin PIN Changed!')));
              }
            },
            child: const Text('Update Admin PIN'),
          ),
          const Divider(height: 32),
          _buildCameraManagementSection(),
          const Divider(height: 32),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () async {
              final confirmController = TextEditingController();
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Permanently Delete School Data?'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'This permanently deletes teachers, students, attendance reports and archive records. Export a backup first. Camera settings and app settings will not be deleted.',
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: confirmController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          labelText: 'Type DELETE to confirm',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(
                        dialogContext,
                        confirmController.text.trim() == 'DELETE',
                      ),
                      child: const Text('Continue'),
                    ),
                  ],
                ),
              );
              confirmController.dispose();
              if (confirmed != true || !mounted) return;
              if (!await _verifyAdminPin() || !mounted) return;

              try {
                for (final collectionName in [
                  'teachers',
                  'students',
                  'attendance_reports',
                  'attendance_records',
                  'archive',
                ]) {
                  final snapshot = await _db.collection(collectionName).get();
                  for (var start = 0; start < snapshot.docs.length; start += 400) {
                    final batch = _db.batch();
                    final end = (start + 400 < snapshot.docs.length)
                        ? start + 400
                        : snapshot.docs.length;
                    for (final doc in snapshot.docs.sublist(start, end)) {
                      batch.delete(doc.reference);
                    }
                    await batch.commit();
                  }
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('School data deleted successfully.')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Data delete nahi ho saka: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.warning),
            label: const Text('Delete All School Data'),
          ),
        ],
      ),
    );
  }
}
