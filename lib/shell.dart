import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'data.dart';
import 'ui.dart';

ThemeData appTheme(Brightness mode) {
  final colors = ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E), brightness: mode);
  final radius = BorderRadius.circular(12);
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surfaceContainerLow,
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surface,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: colors.outlineVariant)),
    ),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: colors.surface, border: OutlineInputBorder(borderRadius: radius)),
  );
}

void open(BuildContext context, String table, Object id) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => Detail(table, id)));

/// Registrations and licenses due within 90 days, soonest first.
List<(String, Rec, int)> renewals() => [
      for (final (table, key) in const [('vehicles', 'regExpiryDate'), ('employees', 'licenseExpiry')])
        for (final r in store.data[table]!)
          if ((daysLeft(r[key]) ?? 999) <= 90) (table, r, daysLeft(r[key])!),
    ]..sort((a, b) => a.$3.compareTo(b.$3));

Widget renewalTile(BuildContext context, (String, Rec, int) item) {
  final (table, r, days) = item;
  final vehicle = table == 'vehicles';
  return ListTile(
    leading: Icon(vehicle ? Icons.directions_car : Icons.badge, color: days < 0 ? Colors.red : Colors.orange),
    title: Text('${r[vehicle ? 'plateNumber' : 'name']}'),
    subtitle: Text(vehicle ? store.t('السنوية', 'Registration') : store.t('إجازة السوق', 'Driver license')),
    trailing: Text(days < 0 ? store.t('منتهية منذ ${-days} يوم', 'Expired ${-days} days ago') : store.t('بعد $days يوم', 'In $days days')),
    onTap: () => open(context, table, r['id']!),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  void go(int i) => setState(() => tab = i);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final pages = [
            (Icons.dashboard_outlined, store.t('الرئيسية', 'Dashboard')),
            (Icons.people_outline, store.t('الموظفين', 'Employees')),
            (Icons.directions_car_outlined, store.t('العجلات', 'Vehicles')),
            (Icons.build_outlined, store.t('سجل الخدمة', 'Service log')),
            (Icons.event_outlined, store.t('التجديدات', 'Renewals')),
            (Icons.settings_outlined, store.t('الإعدادات', 'Settings')),
          ];
          const tables = {1: 'employees', 2: 'vehicles', 3: 'services'};
          final due = renewals();
          return CallbackShortcuts(
            bindings: {
              for (var i = 0; i < pages.length; i++) SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), control: true): () => go(i),
              const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => edit(context, tables[tab] ?? 'employees'),
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: Row(children: [
                  SizedBox(
                    width: 230,
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      child: ListView(padding: const EdgeInsets.all(12), children: [
                        Padding(padding: const EdgeInsets.all(12), child: Text(store.t('الموظفين والعجلات', 'Staff & Fleet'), style: Theme.of(context).textTheme.titleLarge)),
                        for (final (i, (icon, label)) in pages.indexed)
                          ListTile(
                            leading: Icon(icon),
                            title: Text(label),
                            trailing: i == 4 && due.isNotEmpty ? Badge(label: Text('${due.length}')) : null,
                            selected: tab == i,
                            selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            onTap: () => go(i),
                          ),
                        const Divider(),
                        const Text('Ctrl+1…6  •  Ctrl+N', textAlign: TextAlign.center, textDirection: TextDirection.ltr),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: switch (tab) {
                      0 => Dashboard(go),
                      4 => ListView(padding: const EdgeInsets.all(24), children: [
                          if (due.isEmpty) Center(child: Text(store.t('لا توجد تجديدات قريبة', 'Nothing due soon'))),
                          for (final item in due) Card(child: renewalTile(context, item)),
                        ]),
                      5 => const Settings(),
                      _ => Records(tables[tab]!, key: ValueKey(tab)),
                    },
                  ),
                ]),
              ),
            ),
          );
        },
      );
}

class Dashboard extends StatelessWidget {
  final void Function(int) go;
  const Dashboard(this.go, {super.key});

  @override
  Widget build(BuildContext context) {
    final emps = store.data['employees']!, vehs = store.data['vehicles']!;
    num sum(String table, String key) => store.data[table]!.fold<num>(0, (a, r) => a + (r[key] as num));
    final text = Theme.of(context).textTheme;

    Widget stat(String label, String value, IconData icon, int page) => SizedBox(
          width: 250,
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(contentPadding: const EdgeInsets.all(16), leading: Icon(icon, size: 32), title: Text(label), subtitle: Text(value, style: text.headlineSmall), onTap: () => go(page)),
          ),
        );
    Widget panel(String title, List<Widget> children) => SizedBox(
          width: 510,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: text.titleMedium), const SizedBox(height: 12), ...children]),
            ),
          ),
        );
    Widget bars(String table, String key, List<String> groups) => Column(children: [
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 150, child: Text(store.opt(g), overflow: TextOverflow.ellipsis)),
                Expanded(child: LinearProgressIndicator(minHeight: 10, borderRadius: BorderRadius.circular(5), value: store.data[table]!.isEmpty ? 0 : store.data[table]!.where((r) => r[key] == g).length / store.data[table]!.length)),
                SizedBox(width: 40, child: Text('${store.data[table]!.where((r) => r[key] == g).length}', textAlign: TextAlign.end)),
              ]),
            ),
        ]);

    final due = renewals();
    return ListView(padding: const EdgeInsets.all(24), children: [
      Wrap(spacing: 16, runSpacing: 16, children: [
        stat(store.t('الموظفين', 'Employees'), '${emps.length}', Icons.people, 1),
        stat(store.t('العجلات', 'Vehicles'), '${vehs.length}', Icons.directions_car, 2),
        stat(store.t('مجموع الرواتب', 'Total payroll'), store.money(sum('employees', 'salaryNominal') + sum('employees', 'salaryAllowances')), Icons.payments, 1),
        stat(store.t('كلفة الخدمة', 'Service spend'), store.money(sum('services', 'cost')), Icons.build, 3),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 16, runSpacing: 16, children: [
        panel(store.t('حسب مراكز الكلفة', 'By cost center'), [bars('employees', 'costCenter', costCenters)]),
        panel(store.t('حسب الأقسام', 'By department'), [bars('employees', 'department', departments)]),
        panel(store.t('حالة العجلات', 'Vehicle status'), [bars('vehicles', 'status', statuses)]),
        panel(store.t('أقرب التجديدات', 'Next renewals'), [
          if (due.isEmpty) Text(store.t('لا توجد تجديدات قريبة', 'Nothing due soon')),
          for (final item in due.take(5)) renewalTile(context, item),
        ]),
      ]),
    ]);
  }
}

/// Sortable, searchable table used for every record type.
class Records extends StatefulWidget {
  final String table;
  final String? ownerKey;
  final Object? ownerId;
  const Records(this.table, {super.key, this.ownerKey, this.ownerId});
  @override
  State<Records> createState() => _RecordsState();
}

class _RecordsState extends State<Records> {
  static const columns = {
    'employees': ['name', 'fingerprintCode', 'department', 'costCenter', 'shift', 'phone', 'salaryNominal'],
    'vehicles': ['plateNumber', 'type', 'status', 'assignedEmployeeId', 'regExpiryDate'],
    'services': ['date', 'vehicleId', 'kind', 'cost', 'notes'],
  };
  String query = '', filter = '';
  int sort = 0;
  bool up = true;

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    final fields = [for (final k in columns[table]!) schema[table]!.firstWhere((f) => f.key == k)];
    final (filterKey, options) = switch (table) {
      'employees' => ('department', departments),
      'vehicles' => ('status', statuses),
      _ => ('kind', serviceKinds),
    };
    final rows = store.data[table]!.where((r) {
      if (widget.ownerKey != null && r[widget.ownerKey] != widget.ownerId) return false;
      if (filter.isNotEmpty && r[filterKey] != filter) return false;
      return schema[table]!.map((f) => store.display(f, r)).join(' ').toLowerCase().contains(query.toLowerCase());
    }).toList();
    final by = fields[sort];
    rows.sort((a, b) {
      final c = by.type == 'num' ? (a[by.key] as num).compareTo(b[by.key] as num) : store.display(by, a).compareTo(store.display(by, b));
      return up ? c : -c;
    });

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: store.t('بحث', 'Search')), onChanged: (v) => setState(() => query = v))),
          const SizedBox(width: 12),
          DropdownButton<String>(
            value: filter,
            items: [
              DropdownMenuItem(value: '', child: Text(store.t('الكل', 'All'))),
              for (final o in options) DropdownMenuItem(value: o, child: Text(store.opt(o))),
            ],
            onChanged: (v) => setState(() => filter = v!),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: Text(store.t('إضافة', 'Add')),
            onPressed: () => edit(context, table, null, widget.ownerKey == null ? null : {widget.ownerKey!: widget.ownerId}),
          ),
        ]),
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(store.t('${rows.length} سجل', '${rows.length} records'))),
        Expanded(
          child: Card(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: DataTable(
                      showCheckboxColumn: false,
                      sortColumnIndex: sort,
                      sortAscending: up,
                      columns: [
                        for (final f in fields)
                          DataColumn(label: Text(store.t(f.ar, f.en)), onSort: (i, asc) => setState(() { sort = i; up = asc; })),
                        const DataColumn(label: Text('')),
                      ],
                      rows: [
                        for (final r in rows)
                          DataRow(
                            onSelectChanged: (_) => table == 'services' ? edit(context, table, r) : open(context, table, r['id']!),
                            cells: [
                              for (final f in fields) DataCell(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(store.display(f, r), overflow: TextOverflow.ellipsis))),
                              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                IconButton(icon: const Icon(Icons.edit_outlined), tooltip: store.t('تعديل', 'Edit'), onPressed: () => edit(context, table, r)),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: store.t('حذف', 'Delete'),
                                  onPressed: () async {
                                    if (await confirm(context, store.t('حذف هذا السجل؟', 'Delete this record?'))) await store.remove(table, r['id']!);
                                  },
                                ),
                              ])),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
