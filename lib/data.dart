import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class F {
  final String key, ar, en, type;
  final List<String> options;
  final bool required;
  const F(this.key, this.ar, this.en, {this.type = 'text', this.options = const [], this.required = false});
}

const costCenters = ['مشترك', 'ليز', 'بغداد', 'شعلة بغداد'];
const departments = ['الادارة', 'الاشراف', 'المندوبين', 'الحراس (ليلي او نهاري)', 'الحسابات', 'العمال', 'الآليات', 'المخزن'];
const statuses = ['متوفرة', 'قيد العمل', 'صيانة'];
const optionEn = {
  'مشترك': 'Shared', 'ليز': 'Lease', 'بغداد': 'Baghdad', 'شعلة بغداد': 'Shula Baghdad',
  'الادارة': 'Administration', 'الاشراف': 'Supervision', 'المندوبين': 'Representatives',
  'الحراس (ليلي او نهاري)': 'Guards', 'الحسابات': 'Accounting', 'العمال': 'Workers',
  'الآليات': 'Machinery', 'المخزن': 'Warehouse', 'متوفرة': 'Available', 'قيد العمل': 'In use', 'صيانة': 'Maintenance',
};

const schema = {
  'employees': [
    F('name', 'اسم الموظف', 'Name', required: true),
    F('fingerprintCode', 'كود البصمة', 'Fingerprint code'),
    F('costCenter', 'مركز الكلفة', 'Cost center', type: 'select', options: costCenters, required: true),
    F('department', 'القسم', 'Department', type: 'select', options: departments, required: true),
    F('specialty', 'الاختصاص', 'Specialty'),
    F('startDate', 'تاريخ المباشرة', 'Start date', type: 'date'),
    F('workHours', 'وقت الدوام', 'Work hours'),
    F('shift', 'الشفت', 'Shift'),
    F('phone', 'الهاتف', 'Phone'),
    F('salaryNominal', 'الراتب الاسمي', 'Nominal salary', type: 'num'),
    F('salaryAllowances', 'المخصصات', 'Allowances', type: 'num'),
    F('address', 'العنوان', 'Address'),
    F('licenseNumber', 'رقم إجازة السوق', 'License number'),
    F('licenseExpiry', 'نفاذ إجازة السوق', 'License expiry', type: 'date'),
    F('notes', 'ملاحظات', 'Notes', type: 'multi'),
  ],
  'vehicles': [
    F('plateNumber', 'رقم العجلة', 'Plate number', required: true),
    F('type', 'النوع / الموديل', 'Type / model', required: true),
    F('modelYear', 'سنة الصنع / اللون', 'Year / color'),
    F('status', 'الحالة', 'Status', type: 'select', options: statuses, required: true),
    F('assignedEmployeeId', 'منسوبة إلى', 'Assigned to', type: 'employee', required: true),
    F('regStartDate', 'بدء السنوية', 'Registration start', type: 'date'),
    F('regExpiryDate', 'انتهاء السنوية', 'Registration expiry', type: 'date'),
    F('lastTireOrderDate', 'آخر طلب إطارات', 'Last tire order', type: 'date'),
    F('frontTireSize', 'الإطارات الأمامية', 'Front tire size'),
    F('rearTireSize', 'الإطارات الخلفية', 'Rear tire size'),
    F('price', 'سعر العجلة', 'Vehicle price', type: 'num'),
    F('tirePrice', 'سعر الإطارات', 'Tire cost', type: 'num'),
    F('notes', 'ملاحظات', 'Notes', type: 'multi'),
  ],
};

class Bucket {
  final String key, ar, en;
  final bool single;
  const Bucket(this.key, this.ar, this.en, [this.single = false]);
}

const buckets = {
  'employees': [
    Bucket('photo', 'الصورة الشخصية', 'Profile photo', true),
    Bucket('licensePhoto', 'إجازة السوق', 'Driver license', true),
    Bucket('hiringFormPhotos', 'استمارة التعيين', 'Hiring form'),
    Bucket('idPhotosFront', 'المستمسكات (أمام)', 'ID documents (front)'),
    Bucket('idPhotosBack', 'المستمسكات (خلف)', 'ID documents (back)'),
    Bucket('pledgePhotos', 'التعهدات', 'Pledges'),
    Bucket('otherPhotos', 'أخرى', 'Other'),
  ],
  'vehicles': [
    Bucket('regPhotoFront', 'السنوية (أمام)', 'Registration (front)', true),
    Bucket('regPhotoBack', 'السنوية (خلف)', 'Registration (back)', true),
    Bucket('front', 'العجلة من الأمام', 'Vehicle front'),
    Bucket('back', 'العجلة من الخلف', 'Vehicle back'),
    Bucket('side', 'العجلة من الجانبين', 'Vehicle sides'),
  ],
};
const _sideKeys = ['front', 'back', 'side'];

Uint8List _shrink(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Unsupported image');
  var image = img.bakeOrientation(decoded);
  if (image.width > 1200) image = img.copyResize(image, width: 1200);
  return img.encodeJpg(image, quality: 80);
}

typedef Rec = Map<String, Object?>;

Rec clean(String table, Map source) => {
      'id': '${source['id']}',
      if (table == 'vehicles') 'assignedTo': '${source['assignedTo'] ?? ''}',
      for (final f in schema[table]!)
        f.key: f.type == 'num' ? (num.tryParse('${source[f.key]}') ?? 0) : '${source[f.key] ?? ''}',
    };

int? daysLeft(Object? date) {
  final d = DateTime.tryParse('${date ?? ''}');
  return d?.difference(today0()).inDays;
}

DateTime today0() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

class Store extends ChangeNotifier {
  late Database db;
  final data = <String, List<Rec>>{'employees': [], 'vehicles': []};
  final prefs = <String, String>{'lang': 'ar', 'theme': 'light', 'currency': 'د.ع'};

  bool get ar => prefs['lang'] == 'ar';
  String t(String a, String e) => ar ? a : e;
  String opt(String v) => ar ? v : optionEn[v] ?? v;
  String money(num v) =>
      '${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} ${prefs['currency']}';

  Future<void> open() async {
    sqfliteFfiInit();
    final dir = await getApplicationSupportDirectory();
    db = await databaseFactoryFfi.openDatabase(p.join(dir.path, 'fleet.db'),
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (d, _) async {
              for (final e in schema.entries) {
                final cols = e.value.map((f) => '"${f.key}" ${f.type == 'num' ? 'REAL' : 'TEXT'}').join(', ');
                final extra = e.key == 'vehicles' ? ', assignedTo TEXT' : '';
                await d.execute('CREATE TABLE ${e.key} (id TEXT PRIMARY KEY, $cols$extra)');
              }
              await d.execute('CREATE TABLE photos (id INTEGER PRIMARY KEY AUTOINCREMENT, owner TEXT, bucket TEXT, bytes BLOB)');
              await d.execute('CREATE INDEX photos_owner ON photos(owner, bucket)');
              await d.execute('CREATE TABLE prefs (key TEXT PRIMARY KEY, value TEXT)');
            }));
    for (final r in await db.query('prefs')) {
      prefs['${r['key']}'] = '${r['value']}';
    }
    await reload();
  }

  Future<void> reload() async {
    for (final table in schema.keys) {
      data[table] = await db.query(table, orderBy: 'rowid');
    }
    notifyListeners();
  }

  Rec? find(String table, Object? id) {
    for (final r in data[table]!) {
      if (r['id'] == id) return r;
    }
    return null;
  }

  String assignee(Rec v) => '${find('employees', v['assignedEmployeeId'])?['name'] ?? v['assignedTo'] ?? ''}';

  Future<void> save(String table, Rec row) async {
    final r = clean(table, row);
    if (table == 'vehicles') r['assignedTo'] = find('employees', r['assignedEmployeeId'])?['name'] ?? r['assignedTo'];
    // Update first so the row keeps its position in the list.
    if (await db.update(table, r, where: 'id = ?', whereArgs: [r['id']]) == 0) await db.insert(table, r);
    await reload();
  }

  Future<void> remove(String table, Object id) async {
    await db.transaction((tx) async {
      await tx.delete(table, where: 'id = ?', whereArgs: [id]);
      await tx.delete('photos', where: 'owner = ?', whereArgs: [id]);
    });
    await reload();
  }

  Future<List<Rec>> photos(Object owner, String bucket) =>
      db.query('photos', where: 'owner = ? AND bucket = ?', whereArgs: [owner, bucket], orderBy: 'id');

  Future<void> addPhoto(Object owner, Bucket b, Uint8List raw) async {
    final bytes = await compute(_shrink, raw);
    if (b.single) await db.delete('photos', where: 'owner = ? AND bucket = ?', whereArgs: [owner, b.key]);
    await db.insert('photos', {'owner': owner, 'bucket': b.key, 'bytes': bytes});
    notifyListeners();
  }

  Future<void> removePhoto(Object id) async {
    await db.delete('photos', where: 'id = ?', whereArgs: [id]);
    notifyListeners();
  }

  Future<void> setPref(String key, String value) async {
    prefs[key] = value;
    await db.insert('prefs', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  /// Same JSON layout as the web app's backup file.
  Future<void> exportJson(String path) async {
    final out = <String, Object>{'departments': departments};
    for (final table in schema.keys) {
      final list = [];
      for (final row in data[table]!) {
        final m = Map<String, Object?>.of(row);
        final sides = <String, Object>{};
        for (final b in buckets[table]!) {
          final urls = [for (final r in await photos(row['id']!, b.key)) 'data:image/jpeg;base64,${base64Encode(r['bytes'] as Uint8List)}'];
          if (_sideKeys.contains(b.key)) {
            sides[b.key] = urls;
          } else {
            m[b.key] = b.single ? (urls.isEmpty ? '' : urls.first) : urls;
          }
        }
        if (table == 'vehicles') m['photosBySide'] = sides;
        list.add(m);
      }
      out[table] = list;
    }
    await File(path).writeAsString(jsonEncode(out));
  }

  Future<void> importJson(String path) async {
    final json = jsonDecode(await File(path).readAsString());
    if (json is! Map || json['employees'] is! List) throw const FormatException('Not a backup file');
    await db.transaction((tx) async {
      await tx.delete('photos');
      for (final table in schema.keys) {
        await tx.delete(table);
        for (final Map item in (json[table] as List? ?? [])) {
          final src = Map.of(item);
          if (table == 'employees') src['salaryNominal'] ??= src['salary'];
          if (table == 'vehicles') {
            if ('${src['regPhotoFront'] ?? ''}'.isEmpty) src['regPhotoFront'] = src['regPhoto'];
            src.addAll(src['photosBySide'] as Map? ?? {'front': src['photos']});
            if ('${src['assignedEmployeeId'] ?? ''}'.isEmpty) {
              final match = await tx.query('employees', where: 'name = ?', whereArgs: [src['assignedTo']]);
              if (match.isNotEmpty) src['assignedEmployeeId'] = match.first['id'];
            }
          }
          await tx.insert(table, clean(table, src));
          for (final b in buckets[table]!) {
            final v = src[b.key];
            for (final url in (v is List ? v : [v])) {
              if (url is String && url.startsWith('data:')) {
                await tx.insert('photos', {'owner': '${src['id']}', 'bucket': b.key, 'bytes': UriData.parse(url).contentAsBytes()});
              }
            }
          }
        }
      }
    });
    await reload();
  }

  Future<void> exportCsv(String table, String path) async {
    String cell(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
    final fields = schema[table]!;
    final lines = [
      fields.map((f) => cell(t(f.ar, f.en))).join(','),
      for (final r in data[table]!)
        fields.map((f) => cell(f.type == 'employee' ? assignee(r) : r[f.key])).join(','),
    ];
    await File(path).writeAsString('\uFEFF${lines.join('\r\n')}');
  }
}

final store = Store();
