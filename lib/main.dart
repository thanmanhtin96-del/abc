import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const XiaomiBudgetApp());
}

class XiaomiBudgetApp extends StatelessWidget {
  const XiaomiBudgetApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quản Lý 4 Quỹ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0E14),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF34D399),
          surface: Color(0xFF151A24),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF151A24),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF232B3A), width: 1),
          ),
        ),
      ),
      home: const BudgetHomePage(),
    );
  }
}

class FundItem {
  final String id;
  final String title;
  final String subtitle;
  final Color color;
  double limit;
  double spent;

  FundItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.limit,
    required this.spent,
  });

  double get remaining => limit - spent;
  double get progress => limit <= 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
  bool get isOver => limit > 0 && spent > limit;

  Map<String, dynamic> toJson() => {
        'id': id,
        'limit': limit,
        'spent': spent,
      };
}

class ExpenseRecord {
  final String id;
  final String fundId;
  final double amount;
  final String note;
  final DateTime date;

  ExpenseRecord({
    required this.id,
    required this.fundId,
    required this.amount,
    required this.note,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fundId': fundId,
        'amount': amount,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory ExpenseRecord.fromJson(Map<String, dynamic> json) => ExpenseRecord(
        id: json['id'] ?? '',
        fundId: json['fundId'] ?? 'essential',
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        note: json['note'] ?? '',
        date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      );
}

class BudgetHomePage extends StatefulWidget {
  const BudgetHomePage({super.key});

  @override
  State<BudgetHomePage> createState() => _BudgetHomePageState();
}

class _BudgetHomePageState extends State<BudgetHomePage> {
  static const MethodChannel _wallpaperChannel =
      MethodChannel('com.example.xiaomi_budget/wallpaper');

  final GlobalKey _lockScreenCanvasKey = GlobalKey();
  final NumberFormat _vndFormat = NumberFormat('#,###', 'vi_VN');

  late List<FundItem> _funds;
  List<ExpenseRecord> _history = [];
  bool _isUpdatingLockscreen = false;
  String _lastSyncText = 'Chưa đồng bộ màn hình khóa';

  @override
  void initState() {
    super.initState();
    _funds = [
      FundItem(
        id: 'essential',
        title: 'Chi phí thiết yếu cố định',
        subtitle: 'Nhà ở, điện nước, ăn uống cơ bản',
        color: const Color(0xFF38BDF8), // Cyan Blue
        limit: 0,
        spent: 0,
      ),
      FundItem(
        id: 'flexible',
        title: 'Chi phí linh hoạt & hưởng thụ',
        subtitle: 'Cà phê, giải trí, mua sắm cá nhân',
        color: const Color(0xFFF59E0B), // Amber
        limit: 0,
        spent: 0,
      ),
      FundItem(
        id: 'emergency',
        title: 'Quỹ dự phòng & mục tiêu ngắn hạn',
        subtitle: 'Y tế, sửa chữa, du lịch, kế hoạch gần',
        color: const Color(0xFFA78BFA), // Violet
        limit: 0,
        spent: 0,
      ),
      FundItem(
        id: 'investment',
        title: 'Tiết kiệm & đầu tư dài hạn',
        subtitle: 'Tích lũy tài sản, vàng, chứng khoán',
        color: const Color(0xFF34D399), // Emerald
        limit: 0,
        spent: 0,
      ),
    ];
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final fundsRaw = prefs.getString('funds_data_v1');
    final historyRaw = prefs.getString('history_data_v1');
    final syncRaw = prefs.getString('last_sync_v1');

    if (fundsRaw != null) {
      final List decoded = jsonDecode(fundsRaw);
      for (var item in decoded) {
        final idx = _funds.indexWhere((f) => f.id == item['id']);
        if (idx != -1) {
          _funds[idx].limit = (item['limit'] as num?)?.toDouble() ?? 0.0;
          _funds[idx].spent = (item['spent'] as num?)?.toDouble() ?? 0.0;
        }
      }
    }
    if (historyRaw != null) {
      final List decoded = jsonDecode(historyRaw);
      _history = decoded.map((e) => ExpenseRecord.fromJson(e)).toList();
    }
    if (syncRaw != null) {
      _lastSyncText = syncRaw;
    }
    if (mounted) setState(() {});
  }

  Future<void> _saveData({bool syncLockScreen = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'funds_data_v1', jsonEncode(_funds.map((e) => e.toJson()).toList()));
    await prefs.setString('history_data_v1',
        jsonEncode(_history.map((e) => e.toJson()).toList()));

    if (syncLockScreen) {
      await _updateLockScreenWallpaper();
    }
  }

  Future<void> _updateLockScreenWallpaper() async {
    if (_isUpdatingLockscreen) return;
    setState(() => _isUpdatingLockscreen = true);

    try {
      await Future.delayed(const Duration(milliseconds: 120));
      final boundary = _lockScreenCanvasKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;

      // Render ở độ phân giải cao sắc nét cho màn hình Xiaomi 15 (1200x2670)
      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final tempFile = File('${Directory.systemTemp.path}/lockscreen_budget.png');
      await tempFile.writeAsBytes(pngBytes, flush: true);

      final bool success = await _wallpaperChannel.invokeMethod(
        'setLockScreenWallpaper',
        {'path': tempFile.path},
      );

      final nowStr = DateFormat('HH:mm dd/MM').format(DateTime.now());
      final prefs = await SharedPreferences.getInstance();
      final statusMsg = success
          ? 'Đã cập nhật màn hình khóa lúc $nowStr'
          : 'Lỗi quyền đặt hình nền khóa';
      await prefs.setString('last_sync_v1', statusMsg);

      if (mounted) {
        setState(() => _lastSyncText = statusMsg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Đã đẩy bảng 4 quỹ lên màn hình khóa Xiaomi 15!'
                : 'Không thể đặt hình nền khóa. Hãy kiểm tra quyền ứng dụng.'),
            backgroundColor:
                success ? const Color(0xFF059669) : const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi cập nhật hình nền: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingLockscreen = false);
    }
  }

  String _formatMoney(double val) {
    return '${_vndFormat.format(val.round())} đ';
  }

  void _showEditLimitsSheet() {
    final controllers = {
      for (var f in _funds)
        f.id: TextEditingController(
            text: f.limit > 0 ? f.limit.round().toString() : '')
    };

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Thiết lập hạn mức 4 quỹ (VNĐ)',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tự nhập số tiền ngân sách cho từng quỹ trong tháng:',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ..._funds.map((f) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: controllers[f.id],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: f.title,
                        labelStyle: TextStyle(color: f.color, fontSize: 14),
                        hintText: 'Ví dụ: 5000000',
                        suffixText: 'VNĐ',
                        filled: true,
                        fillColor: const Color(0xFF0B0E14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  )),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    setState(() {
                      for (var f in _funds) {
                        final raw = controllers[f.id]!
                            .text
                            .replaceAll(RegExp(r'[^0-9]'), '');
                        f.limit = double.tryParse(raw) ?? 0.0;
                      }
                    });
                    Navigator.pop(ctx);
                    _saveData(syncLockScreen: true);
                  },
                  child: const Text(
                    'Lưu hạn mức & Cập nhật Màn hình khóa',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddExpenseSheet([String? preselectedFundId]) {
    String selectedId = preselectedFundId ?? _funds.first.id;
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ghi chép khoản chi / trích quỹ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: selectedId,
                dropdownColor: const Color(0xFF1E2534),
                decoration: InputDecoration(
                  labelText: 'Chọn nhóm quỹ',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: _funds
                    .map((f) => DropdownMenuItem(
                          value: f.id,
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                    color: f.color, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 8),
                              Text(f.title, style: const TextStyle(fontSize: 14)),
                            ],
                          ),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedId = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountController,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Số tiền (VNĐ)',
                  hintText: 'Ví dụ: 150000',
                  suffixText: 'VNĐ',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: InputDecoration(
                  labelText: 'Ghi chú (tùy chọn)',
                  hintText: 'Ăn trưa, đổ xăng, mua vàng...',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF34D399),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    final raw = amountController.text
                        .replaceAll(RegExp(r'[^0-9]'), '');
                    final amount = double.tryParse(raw) ?? 0.0;
                    if (amount <= 0) return;

                    setState(() {
                      final fund =
                          _funds.firstWhere((f) => f.id == selectedId);
                      fund.spent += amount;
                      _history.insert(
                        0,
                        ExpenseRecord(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          fundId: selectedId,
                          amount: amount,
                          note: noteController.text.trim().isEmpty
                              ? fund.title
                              : noteController.text.trim(),
                          date: DateTime.now(),
                        ),
                      );
                    });
                    Navigator.pop(ctx);
                    _saveData(syncLockScreen: true);
                  },
                  child: const Text(
                    'Lưu & Cập nhật Màn hình khóa',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmResetMonth() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF151A24),
        title: const Text('Đặt lại chi tiêu tháng mới?'),
        content: const Text(
            'Số tiền đã chi của cả 4 quỹ sẽ về 0 đ (giữ nguyên hạn mức đã nhập).'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              setState(() {
                for (var f in _funds) {
                  f.spent = 0;
                }
                _history.clear();
              });
              Navigator.pop(ctx);
              _saveData(syncLockScreen: true);
            },
            child: const Text('Đặt lại', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalLimit = _funds.fold(0.0, (sum, f) => sum + f.limit);
    final totalSpent = _funds.fold(0.0, (sum, f) => sum + f.spent);
    final totalRemaining = totalLimit - totalSpent;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0E14),
        elevation: 0,
        title: const Text('Quản Lý 4 Quỹ',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Nhập hạn mức 4 quỹ',
            onPressed: _showEditLimitsSheet,
            icon: const Icon(Icons.tune_rounded, color: Color(0xFF38BDF8)),
          ),
          IconButton(
            tooltip: 'Đặt lại tháng mới',
            onPressed: _confirmResetMonth,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. Canvas ẩn tỷ lệ 9:20 (chuẩn màn hình Xiaomi 15: 1200x2670) để chụp thành hình nền khóa
          Transform.translate(
            offset: const Offset(-9999, -9999),
            child: RepaintBoundary(
              key: _lockScreenCanvasKey,
              child: _buildLockScreenWallpaperArtboard(
                  totalLimit, totalSpent, totalRemaining),
            ),
          ),

          // 2. Giao diện chính trên App
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              // Thẻ tổng quan + nút đồng bộ nhanh
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF172033), Color(0xFF0F172A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF28354D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('TỔNG NGÂN SÁCH CÒN LẠI',
                            style: TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                                letterSpacing: 1)),
                        InkWell(
                          onTap: _updateLockScreenWallpaper,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF38BDF8).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color:
                                      const Color(0xFF38BDF8).withOpacity(0.4)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _isUpdatingLockscreen
                                      ? Icons.sync
                                      : Icons.lock_outline_rounded,
                                  size: 14,
                                  color: const Color(0xFF38BDF8),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _isUpdatingLockscreen
                                      ? 'Đang vẽ...'
                                      : 'Đẩy lên Màn khóa',
                                  style: const TextStyle(
                                      color: Color(0xFF38BDF8),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        )
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatMoney(totalRemaining),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: totalRemaining < 0
                            ? Colors.redAccent
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Đã dùng: ${_formatMoney(totalSpent)} / Tổng: ${_formatMoney(totalLimit)}',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _lastSyncText,
                      style: const TextStyle(
                          color: Color(0xFF34D399), fontSize: 11),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('4 NHÓM QUỸ CHI TIÊU',
                      style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.bold)),
                  TextButton.icon(
                    onPressed: _showEditLimitsSheet,
                    icon: const Icon(Icons.edit, size: 15),
                    label: const Text('Sửa hạn mức'),
                  )
                ],
              ),

              // Danh sách 4 quỹ
              ..._funds.map((f) => _buildFundCard(f)),

              const SizedBox(height: 16),
              const Text('LỊCH SỬ GẦN ĐÂY',
                  style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'Chưa có giao dịch nào. Bấm "+ Nhập chi tiêu" bên dưới.',
                      style: TextStyle(color: Colors.white38, fontSize: 13),
                    ),
                  ),
                )
              else
                ..._history.take(15).map((item) {
                  final fund = _funds.firstWhere(
                    (f) => f.id == item.fundId,
                    orElse: () => _funds.first,
                  );
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF151A24),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: fund.color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.note,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14)),
                              Text(
                                '${fund.title} • ${DateFormat('HH:mm dd/MM').format(item.date)}',
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '-${_formatMoney(item.amount)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseSheet(),
        backgroundColor: const Color(0xFF38BDF8),
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nhập chi tiêu',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildFundCard(FundItem f) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showAddExpenseSheet(f.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration:
                        BoxDecoration(color: f.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      f.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  Text(
                    f.limit > 0
                        ? '${(f.spent / f.limit * 100).toStringAsFixed(0)}%'
                        : '0%',
                    style: TextStyle(
                      color: f.isOver ? Colors.redAccent : f.color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(f.subtitle,
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: f.progress,
                  minHeight: 8,
                  backgroundColor: const Color(0xFF0B0E14),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    f.isOver ? Colors.redAccent : f.color,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Đã chi: ${_formatMoney(f.spent)}',
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(
                    'Còn: ${_formatMoney(f.remaining)}',
                    style: TextStyle(
                      color: f.remaining < 0
                          ? Colors.redAccent
                          : const Color(0xFF34D399),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Artboard tỷ lệ 400 x 890 (render x3.0 = 1200 x 2670 px - chuẩn Xiaomi 15)
  /// Nửa trên để trống cho đồng hồ HyperOS; nửa dưới đặt bảng 4 quỹ Dark Mode OLED
  Widget _buildLockScreenWallpaperArtboard(
      double totalLimit, double totalSpent, double totalRemaining) {
    return Container(
      width: 400,
      height: 890,
      color: const Color(0xFF05070B), // Đen sâu OLED tiết kiệm pin Xiaomi 15
      padding: const EdgeInsets.fromLTRB(24, 300, 24, 70),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF111622),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF232D42), width: 1.2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'THEO DÕI 4 QUỸ CHI TIÊU',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                    ),
                    Text(
                      DateFormat('dd/MM HH:mm').format(DateTime.now()),
                      style:
                          const TextStyle(color: Colors.white38, fontSize: 10),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      'Còn: ${_formatMoney(totalRemaining)}',
                      style: TextStyle(
                        color: totalRemaining < 0
                            ? Colors.redAccent
                            : const Color(0xFF34D399),
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Tổng: ${_formatMoney(totalLimit)}',
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
                const Divider(color: Color(0xFF232D42), height: 22),
                ..._funds.map((f) => Padding(
                      padding: const EdgeInsets.only(bottom: 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  f.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_formatMoney(f.remaining)} / ${_formatMoney(f.limit)}',
                                style: TextStyle(
                                  color: f.isOver
                                      ? Colors.redAccent
                                      : Colors.white70,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: f.progress,
                              minHeight: 7,
                              backgroundColor: const Color(0xFF1E2638),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                f.isOver ? Colors.redAccent : f.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
