import 'package:file_selector/file_selector.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'data.dart';
import 'shell.dart';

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

Future<void> edit(BuildContext context, String table, [Rec? row, Rec? preset]) async {
  if (table == 'services' && store.data['vehicles']!.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(store.t('أضف عجلة أولاً', 'Add a vehicle first'))));
    return;
  }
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
    if (table == 'services') ...{'date': today, 'kind': serviceKinds.first},
    ...?preset,
    ...?row,
  };
  final controllers = {
    for (final f in schema[table]!)
      if (!const ['select', 'employee', 'vehicle'].contains(f.type)) f.key: TextEditingController(text: values[f.key] == 0 ? '' : '${values[f.key] ?? ''}'.replaceFirst(RegExp(f.type == 'num' ? r'\.0$' : r'(?!)'), '')),
  };

  Widget field(BuildContext c, F f) {
    final label = '${store.t(f.ar, f.en)}${f.required ? ' *' : ''}';
    String? check(Object? v) {
      final text = '${v ?? ''}'.trim();
      if (f.required && text.isEmpty) return store.t('مطلوب', 'Required');
      final unique = f.key == 'fingerprintCode' || f.key == 'plateNumber';
      if (unique && text.isNotEmpty && store.data[table]!.any((r) => r[f.key] == text && r['id'] != values['id'])) {
        return store.t('مستخدم مسبقاً', 'Already used');
      }
      return null;
    }
    if (const ['select', 'employee', 'vehicle'].contains(f.type)) {
      final choices = f.type == 'select'
          ? {for (final o in f.options) o: store.opt(o)}
          : {
              for (final e in store.data['${f.type}s']!) '${e['id']}': '${e[f.type == 'employee' ? 'name' : 'plateNumber']}'
            };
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
        width: 580,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              for (final f in schema[table]!) SizedBox(width: f.type == 'multi' ? 572 : 280, child: field(c, f)),
            ]),
          ),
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
          final emp = table == 'employees';
          return DefaultTabController(
            length: 3,
            child: Scaffold(
              appBar: AppBar(
                title: Text('${r[emp ? 'name' : 'plateNumber']}'),
                actions: [
                  FilledButton.tonalIcon(icon: const Icon(Icons.edit), label: Text(store.t('تعديل', 'Edit')), onPressed: () => edit(context, table, r)),
                  IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () async {
                      if (!await confirm(context, store.t('حذف السجل وجميع ملحقاته؟', 'Delete this record and everything attached?'))) return;
                      await store.remove(table, id);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ],
                bottom: TabBar(tabs: [
                  Tab(text: store.t('المعلومات', 'Details')),
                  Tab(text: store.t('الصور والوثائق', 'Photos & documents')),
                  Tab(text: emp ? store.t('العجلات', 'Vehicles') : store.t('سجل الخدمة', 'Service log')),
                ]),
              ),
              body: TabBarView(children: [
                ListView(padding: const EdgeInsets.all(24), children: [
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    for (final f in schema[table]!)
                      SizedBox(width: 280, child: Card(child: ListTile(title: Text(store.t(f.ar, f.en), style: Theme.of(context).textTheme.labelMedium), subtitle: SelectableText(store.display(f, r))))),
                  ]),
                ]),
                ListView(padding: const EdgeInsets.all(24), children: [for (final b in buckets[table]!) Gallery(id, b)]),
                Records(emp ? 'vehicles' : 'services', ownerKey: emp ? 'assignedEmployeeId' : 'vehicleId', ownerId: id),
              ]),
            ),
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
