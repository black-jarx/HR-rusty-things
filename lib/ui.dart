import 'package:file_selector/file_selector.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'data.dart';

const _images = XTypeGroup(label: 'Images', extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp']);

Future<void> guard(BuildContext context, Future<void> Function() job) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await job();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('${store.t('فشلت العملية', 'Failed')}: $e')));
  }
}

Future<bool> confirm(BuildContext context, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(store.t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(store.t('تأكيد', 'Confirm'))),
      ]),
    ) ??
    false;

String titleOf(String table, Rec r) => '${r[table == 'employees' ? 'name' : 'plateNumber']}';

String subtitleOf(String table, Rec r) {
  if (table == 'employees') {
    final total = (r['salaryNominal'] as num) + (r['salaryAllowances'] as num);
    return '${store.opt('${r['department']}')} • ${store.opt('${r['costCenter']}')} • ${r['fingerprintCode']}\n${r['phone']} • ${store.money(total)}';
  }
  final d = daysLeft(r['regExpiryDate']);
  final reg = d == null
      ? store.t('بدون تاريخ', 'No date')
      : d < 0
          ? store.t('منتهية', 'Expired')
          : d <= 60
              ? store.t('تنتهي خلال $d يوم', 'Expires in $d days')
              : store.t('سارية', 'Valid');
  return '${r['type']} • ${store.opt('${r['status']}')} • $reg\n${store.assignee(r)}';
}

bool expiring(Object? date) => (daysLeft(date) ?? 999) <= 60;

Widget tile(BuildContext context, String table, Rec r) => Card(
      child: ListTile(
        isThreeLine: true,
        leading: CircleAvatar(child: Icon(table == 'employees' ? Icons.person : Icons.directions_car)),
        title: Text(titleOf(table, r)),
        subtitle: Text(subtitleOf(table, r)),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Detail(table, r['id']!))),
      ),
    );

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final items = [
            (Icons.dashboard, store.t('الرئيسية', 'Dashboard')),
            (Icons.people, store.t('الموظفين', 'Employees')),
            (Icons.directions_car, store.t('العجلات', 'Vehicles')),
            (Icons.settings, store.t('الحفظ والإعدادات', 'Backup & settings')),
          ];
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                selectedIndex: tab,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => tab = i),
                destinations: [for (final (icon, label) in items) NavigationRailDestination(icon: Icon(icon), label: Text(label))],
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: switch (tab) {
                  0 => const Dashboard(),
                  1 => const Records('employees', key: ValueKey(1)),
                  2 => const Records('vehicles', key: ValueKey(2)),
                  _ => const Settings(),
                },
              ),
            ]),
          );
        },
      );
}

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext context) {
    final emps = store.data['employees']!, vehs = store.data['vehicles']!;
    Widget stat(String label, int value) => SizedBox(
          width: 190,
          child: Card(child: ListTile(title: Text(label), subtitle: Text('$value', style: Theme.of(context).textTheme.headlineMedium))),
        );
    Widget heading(String text) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 8), child: Text(text, style: Theme.of(context).textTheme.titleLarge));
    return ListView(padding: const EdgeInsets.all(20), children: [
      Wrap(children: [
        stat(store.t('الموظفين', 'Employees'), emps.length),
        stat(store.t('العجلات', 'Vehicles'), vehs.length),
        stat(store.t('عجلات متوفرة', 'Available'), vehs.where((v) => v['status'] == statuses.first).length),
        stat(store.t('سنويات منتهية/قريبة', 'Registrations due'), vehs.where((v) => expiring(v['regExpiryDate'])).length),
        stat(store.t('إجازات سوق منتهية/قريبة', 'Licenses due'), emps.where((e) => expiring(e['licenseExpiry'])).length),
        stat(store.t('بدون كود بصمة', 'No fingerprint'), emps.where((e) => e['fingerprintCode'] == '').length),
      ]),
      heading(store.t('حسب مراكز الكلفة', 'By cost center')),
      Wrap(children: [for (final c in costCenters) stat(store.opt(c), emps.where((e) => e['costCenter'] == c).length)]),
      heading(store.t('سنويات تحتاج متابعة', 'Vehicles needing renewal')),
      for (final v in vehs.where((v) => expiring(v['regExpiryDate']))) tile(context, 'vehicles', v),
    ]);
  }
}

class Records extends StatefulWidget {
  final String table;
  const Records(this.table, {super.key});
  @override
  State<Records> createState() => _RecordsState();
}

class _RecordsState extends State<Records> {
  String query = '';
  final filters = <String, String>{};
  @override
  Widget build(BuildContext context) {
    final emp = widget.table == 'employees';
    final rows = store.data[widget.table]!.where((r) {
      final text = [...r.values, if (!emp) store.assignee(r)].join(' ').toLowerCase();
      return text.contains(query.toLowerCase()) && filters.entries.every((f) => f.value.isEmpty || '${r[f.key]}'.contains(f.value));
    }).toList();
    Widget filter(String key, String all, List<String> options) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: DropdownButton<String>(
            value: filters[key] ?? '',
            items: [
              DropdownMenuItem(value: '', child: Text(all)),
              for (final o in options) DropdownMenuItem(value: o, child: Text(store.opt(o))),
            ],
            onChanged: (v) => setState(() => filters[key] = v!),
          ),
        );
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(context, widget.table),
        icon: const Icon(Icons.add),
        label: Text(emp ? store.t('موظف جديد', 'New employee') : store.t('عجلة جديدة', 'New vehicle')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: store.t('بحث', 'Search')), onChanged: (v) => setState(() => query = v))),
            if (emp) ...[
              filter('costCenter', store.t('كل المراكز', 'All centers'), costCenters),
              filter('department', store.t('كل الأقسام', 'All departments'), departments),
              filter('shift', store.t('كل الشفتات', 'All shifts'), const ['صباحي', 'مسائي']),
            ] else
              filter('status', store.t('كل الحالات', 'All statuses'), statuses),
          ]),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(child: Text(store.t('لا توجد نتائج', 'No results')))
              : ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 90), children: [for (final r in rows) tile(context, widget.table, r)]),
        ),
      ]),
    );
  }
}

Future<void> edit(BuildContext context, String table, [Rec? row]) async {
  if (table == 'vehicles' && store.data['employees']!.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(store.t('أضف موظفاً أولاً', 'Add an employee first'))));
    return;
  }
  final form = GlobalKey<FormState>();
  final today = today0().toIso8601String().substring(0, 10);
  final values = <String, Object?>{
    'id': '${table.substring(0, 3)}_${DateTime.now().millisecondsSinceEpoch}',
    if (table == 'employees') ...{'startDate': today, 'costCenter': costCenters.first, 'department': departments.first},
    if (table == 'vehicles') 'status': statuses.first,
    ...?row,
  };
  final controllers = {
    for (final f in schema[table]!)
      if (f.type != 'select' && f.type != 'employee') f.key: TextEditingController(text: values[f.key] == 0 ? '' : '${values[f.key] ?? ''}'.replaceFirst(RegExp(f.type == 'num' ? r'\.0$' : r'(?!)'), '')),
  };

  Widget field(BuildContext c, F f) {
    final label = '${store.t(f.ar, f.en)}${f.required ? ' *' : ''}';
    String? check(Object? v) => f.required && '${v ?? ''}'.trim().isEmpty ? store.t('مطلوب', 'Required') : null;
    if (f.type == 'select' || f.type == 'employee') {
      final choices = f.type == 'select'
          ? {for (final o in f.options) o: store.opt(o)}
          : {for (final e in store.data['employees']!) '${e['id']}': '${e['name']}'};
      return DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: choices.containsKey(values[f.key]) ? '${values[f.key]}' : null,
        decoration: InputDecoration(labelText: label),
        items: [for (final o in choices.entries) DropdownMenuItem(value: o.key, child: Text(o.value))],
        onChanged: (v) => values[f.key] = v,
        validator: check,
      );
    }
    final ctl = controllers[f.key]!;
    return TextFormField(
      controller: ctl,
      validator: check,
      readOnly: f.type == 'date',
      maxLines: f.type == 'multi' ? 3 : 1,
      keyboardType: f.type == 'num' ? TextInputType.number : null,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: f.type == 'date' ? IconButton(icon: const Icon(Icons.clear), onPressed: () => ctl.clear()) : null,
      ),
      onTap: f.type != 'date'
          ? null
          : () async {
              final d = await showDatePicker(context: c, initialDate: DateTime.tryParse(ctl.text) ?? DateTime.now(), firstDate: DateTime(1950), lastDate: DateTime(2100));
              if (d != null) ctl.text = d.toIso8601String().substring(0, 10);
            },
    );
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(key: form, child: Column(children: [for (final f in schema[table]!) Padding(padding: const EdgeInsets.only(bottom: 8), child: field(c, f))])),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(store.t('إلغاء', 'Cancel'))),
        FilledButton(
          onPressed: () async {
            if (!form.currentState!.validate()) return;
            for (final e in controllers.entries) {
              values[e.key] = e.value.text.trim();
            }
            await guard(c, () => store.save(table, values));
            if (c.mounted) Navigator.pop(c);
          },
          child: Text(store.t('حفظ', 'Save')),
        ),
      ],
    ),
  );
}

class Detail extends StatelessWidget {
  final String table;
  final Object id;
  const Detail(this.table, this.id, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final r = store.find(table, id);
          if (r == null) return Scaffold(appBar: AppBar());
          String show(F f) {
            if (f.type == 'employee') return store.assignee(r);
            if (f.type == 'num') return store.money(r[f.key] as num);
            return '${r[f.key]}'.isEmpty ? '—' : store.opt('${r[f.key]}');
          }

          return Scaffold(
            appBar: AppBar(title: Text(titleOf(table, r)), actions: [
              IconButton(icon: const Icon(Icons.edit), tooltip: store.t('تعديل', 'Edit'), onPressed: () => edit(context, table, r)),
              IconButton(
                icon: const Icon(Icons.delete),
                tooltip: store.t('حذف', 'Delete'),
                onPressed: () async {
                  if (!await confirm(context, store.t('حذف السجل وجميع صوره؟', 'Delete this record and its photos?'))) return;
                  await store.remove(table, id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ]),
            body: ListView(padding: const EdgeInsets.all(20), children: [
              Wrap(children: [
                for (final f in schema[table]!) SizedBox(width: 260, child: ListTile(title: Text(store.t(f.ar, f.en)), subtitle: SelectableText(show(f)))),
              ]),
              if (table == 'employees')
                for (final v in store.data['vehicles']!.where((v) => v['assignedEmployeeId'] == id)) tile(context, 'vehicles', v),
              for (final b in buckets[table]!) Gallery(id, b),
            ]),
          );
        },
      );
}

class Gallery extends StatelessWidget {
  final Object owner;
  final Bucket bucket;
  const Gallery(this.owner, this.bucket, {super.key});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextButton.icon(
              icon: const Icon(Icons.add_photo_alternate),
              label: Text(store.t(bucket.ar, bucket.en)),
              onPressed: () => guard(context, () async {
                final files = bucket.single
                    ? [await openFile(acceptedTypeGroups: [_images])].nonNulls.toList()
                    : await openFiles(acceptedTypeGroups: [_images]);
                for (final f in files) {
                  await store.addPhoto(owner, bucket, await f.readAsBytes());
                }
              }),
            ),
            FutureBuilder(
              future: store.photos(owner, bucket.key),
              builder: (context, snap) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in snap.data ?? <Rec>[])
                  Stack(children: [
                    InkWell(
                      onTap: () => showDialog(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(p['bytes'] as Uint8List)))),
                      child: Image.memory(p['bytes'] as Uint8List, width: 180, height: 130, fit: BoxFit.cover, cacheWidth: 360),
                    ),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () async {
                        if (await confirm(context, store.t('حذف الصورة؟', 'Delete this photo?'))) await store.removePhoto(p['id']!);
                      },
                    ),
                  ]),
              ]),
            ),
          ]),
        ),
      );
}

class Settings extends StatelessWidget {
  const Settings({super.key});

  Future<void> _save(BuildContext context, String name, Future<void> Function(String) write) => guard(context, () async {
        final to = await getSaveLocation(suggestedName: name);
        if (to == null) return;
        await write(to.path);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(store.t('تم الحفظ', 'Saved'))));
      });

  @override
  Widget build(BuildContext context) {
    final date = today0().toIso8601String().substring(0, 10);
    Widget action(IconData icon, String label, VoidCallback run) => Card(child: ListTile(leading: Icon(icon), title: Text(label), onTap: run));
    return ListView(padding: const EdgeInsets.all(20), children: [
      action(Icons.save, store.t('حفظ نسخة احتياطية (JSON)', 'Save backup (JSON)'), () => _save(context, 'backup_$date.json', store.exportJson)),
      action(Icons.restore, store.t('استعادة نسخة احتياطية', 'Restore backup'), () => guard(context, () async {
            final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'JSON', extensions: ['json'])]);
            if (f == null || !context.mounted) return;
            if (await confirm(context, store.t('سيتم استبدال كل البيانات الحالية', 'All current data will be replaced'))) await store.importJson(f.path);
          })),
      action(Icons.table_chart, store.t('تصدير الموظفين (CSV)', 'Export employees (CSV)'), () => _save(context, 'employees_$date.csv', (p) => store.exportCsv('employees', p))),
      action(Icons.table_chart, store.t('تصدير العجلات (CSV)', 'Export vehicles (CSV)'), () => _save(context, 'vehicles_$date.csv', (p) => store.exportCsv('vehicles', p))),
      action(Icons.language, store.t('English', 'العربية'), () => store.setPref('lang', store.ar ? 'en' : 'ar')),
      action(Icons.dark_mode, store.t('تبديل المظهر', 'Toggle theme'), () => store.setPref('theme', store.prefs['theme'] == 'dark' ? 'light' : 'dark')),
      for (final c in const ['د.ع', 'IQD', r'$'])
        action(store.prefs['currency'] == c ? Icons.radio_button_checked : Icons.radio_button_off, '${store.t('العملة', 'Currency')}: $c', () => store.setPref('currency', c)),
    ]);
  }
}
