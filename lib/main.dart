import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'camera.dart';
import 'data.dart';

const bg = Color(0xff06122b), card = Color(0xff0d1d3f), blue = Color(0xff1677ff),
    green = Color(0xff00d68f), amber = Color(0xffffc414), red = Color(0xffff4d67), purple = Color(0xff9b6bff);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  // قيم افتراضية عشان ماتتكتبش كل مرة
  const defaults = {
    'url': 'postgresql://postgres.jjlnxlygrunslixqlcqx:01277659141Mm@aws-1-eu-west-1.pooler.supabase.com:5432/postgres',
    'worker': 'https://maintenance.hooda-179.workers.dev',
    'token': '01277659141Mm',
  };
  for (final e in defaults.entries) {
    if ((prefs.getString(e.key) ?? '').isEmpty) await prefs.setString(e.key, e.value);
  }
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: blue, surface: card)),
    home: const Home(),
  ));
}

Color stateColor(Rec t) => isLate(t) ? red : t['status'] == done ? green : t['status'] == running ? blue : amber;
String stateName(Rec t) => isLate(t) ? 'متأخرة' : '${t['status']}';
String picture(Rec t) {
  final e = '${t['equipment']} ${t['description']}';
  final n = e.contains('رول') ? 'roller' : e.contains('جير') ? 'gear' : e.contains('موتور') || e.contains('محرك') ? 'motor' : 'belt';
  return 'assets/$n.jpg';
}

Widget box(Widget child, {Color color = card, EdgeInsets pad = const EdgeInsets.all(12), VoidCallback? tap}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.white12)),
        child: InkWell(onTap: tap, borderRadius: BorderRadius.circular(16), child: Padding(padding: pad, child: child)),
      ),
    );

Widget stat(String value, String label, Color c, IconData icon, [VoidCallback? tap]) => Expanded(
    child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: box(
            Column(children: [
              Icon(icon, color: c, size: 28),
              Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              FittedBox(child: Text(label)),
              const SizedBox(height: 6),
              Container(height: 3, color: c),
            ]),
            color: Color.alphaBlend(c.withOpacity(.18), bg), pad: const EdgeInsets.all(8), tap: tap)));

Widget chips(List<String> names, int sel, ValueChanged<int> pick) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(children: [
      for (var i = 0; i < names.length; i++)
        Padding(padding: const EdgeInsetsDirectional.only(end: 6),
            child: ChoiceChip(label: Text(names[i]), selected: sel == i, selectedColor: blue, showCheckmark: false, onSelected: (_) => pick(i))),
    ]));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 2, filter = 0, period = 0, kind = 0, line = 0;
  String search = '';
  String? day;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => prefs.getString('url') == null ? settings() : run(load));
  }

  Future<void> run(Future<void> Function() job) async {
    setState(() => busy = true);
    try {
      await job();
      if (job != load) await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الاتصال أو الحفظ: ${e.runtimeType}')));
    }
    if (mounted) setState(() => busy = false);
  }

  void go(int t, [int f = 0]) => setState(() { tab = t; filter = f; search = ''; });

  Future<void> settings() async {
    final url = TextEditingController(text: prefs.getString('url'));
    final name = TextEditingController(text: prefs.getString('name') ?? 'م. محمود');
    final worker = TextEditingController(text: prefs.getString('worker'));
    final token = TextEditingController(text: prefs.getString('token'));
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
          title: const Text('الإعدادات'),
          scrollable: true,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'اسمك')),
            TextField(controller: url, obscureText: true, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رابط Supabase (postgresql://...)')),
            TextField(controller: worker, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'رابط Cloudflare Worker (https://...)')),
            TextField(controller: token, obscureText: true, textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة سر رفع الصور')),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ'))],
        ));
    if (ok != true) return;
    await prefs.setString('url', url.text.trim());
    await prefs.setString('name', name.text.trim());
    await prefs.setString('worker', worker.text.trim());
    await prefs.setString('token', token.text.trim());
    run(load);
  }

  Widget order(Rec t) {
    final c = stateColor(t);
    return box(
        Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: t['photo_url'] == null
              ? Image.asset(picture(t), width: 74, height: 68, fit: BoxFit.cover)
              : Image.network('${t['photo_url']}', width: 74, height: 68, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Image.asset(picture(t), width: 74, height: 68, fit: BoxFit.cover))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['description']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${t['line']} - ${t['equipment']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text('المسؤول: ${t['techs']}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text('${t['due']}  •  #WO-${t['id']}  •  ${t['priority']}', style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ])),
          Text(stateName(t), style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 12)),
        ]),
        color: Color.alphaBlend(c.withOpacity(.08), card), tap: () => details(t));
  }

  Widget shot(String label, Object? url) => url == null
      ? const SizedBox()
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
          SizedBox(height: 220, child: InteractiveViewer(child: Image.network('$url',
              errorBuilder: (_, __, ___) => const Center(child: Text('تعذر تحميل الصورة'))))),
        ]);

  List<Widget> doneInfo(Rec t) => [
        Text('تاريخ التسجيل: ${t['created']}\nتاريخ الاستحقاق: ${t['due']}\nالمسؤول: ${t['techs']}'),
        for (final h in history.where((h) => h['task_id'] == t['id']))
          Text('تم الإنجاز: ${h['done_on']}\nما تم تنفيذه: ${h['work']}\nالمنفذون: ${h['technicians']}'),
      ];

  Future<void> addAfterPhoto(int id) async {
    if ((prefs.getString('worker') ?? '').isEmpty) return settings();
    final photo = await Navigator.push<XFile>(context,
        MaterialPageRoute(builder: (_) => const CameraScreen(title: 'صورة بعد الصيانة')));
    if (photo != null && mounted) await run(() => saveAfterPhoto(id, photo));
  }

  void details(Rec t) {
    final work = TextEditingController();
    final who = <int>{};
    String? error;
    showModalBottomSheet(context: context, isScrollControlled: true, builder: (c) => StatefulBuilder(builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.viewInsetsOf(c).bottom + 24),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${t['description']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text('${t['line']} - ${t['equipment']}\n${t['type']} • ${t['priority']} • ${stateName(t)}\n${t['notes'] ?? ''}'),
            if (t['status'] == done) ...doneInfo(t),
            shot('قبل الصيانة', t['photo_url']),
            shot('بعد الصيانة', t['photo_after_url']),
            OutlinedButton.icon(icon: const Icon(Icons.photo_camera),
                label: Text(t['photo_after_url'] == null ? 'صورة بعد الصيانة' : 'تغيير صورة بعد الصيانة'),
                onPressed: () { Navigator.pop(c); addAfterPhoto(t['id']); }),
            if (t['status'] != done) ...[
              if (t['status'] == waiting)
                OutlinedButton(onPressed: () { Navigator.pop(c); run(() => start(t['id'], t['status'])); }, child: const Text('بدء التنفيذ')),
              TextField(controller: work, decoration: const InputDecoration(labelText: 'ما تم تنفيذه')),
              const SizedBox(height: 8),
              if ('${t['techs']}'.isEmpty) ...[
                const Text('اختر الفني'),
                Wrap(spacing: 6, children: [
                  for (final p in techs)
                    FilterChip(label: Text(p['name']), selected: who.contains(p['id']),
                        onSelected: (on) => set(() => on ? who.add(p['id']) : who.remove(p['id']))),
                ]),
              ],
              if (error != null) Text(error!, style: const TextStyle(color: red)),
              FilledButton(onPressed: () {
                final names = '${t['techs']}'.isNotEmpty
                    ? '${t['techs']}'
                    : techs.where((p) => who.contains(p['id'])).map((p) => p['name']).join('، ');
                if (work.text.trim().isEmpty) return set(() => error = 'اكتب ما تم تنفيذه');
                if (names.isEmpty) return set(() => error = 'اختر فني واحد على الأقل');
                Navigator.pop(c);
                run(() => complete(t['id'], work.text.trim(), names, who.toList()));
              }, child: const Text('إكمال المهمة')),
            ],
          ])),
        )));
  }

  Future<void> addWithPhoto() async {
    if (lines.isEmpty) return settings();
    if ((prefs.getString('worker') ?? '').isEmpty) return settings();
    final photo = await Navigator.push<XFile>(context, MaterialPageRoute(builder: (_) => const CameraScreen()));
    if (photo != null && mounted) await add(photo);
  }

  Future<void> add([XFile? photo]) async {
    var saving = false;
    String? error, photoUrl;
    if (lines.isEmpty) return settings();
    final eq = TextEditingController(), desc = TextEditingController();
    int lineId = lines.first['id'];
    var type = types[1], pr = priorities[2], due = DateTime.now();
    final who = <int>{};
    Widget drop<T>(String label, T v, Map<T, String> items, ValueChanged<T?> f) => DropdownButtonFormField<T>(
        value: v, decoration: InputDecoration(labelText: label), onChanged: f,
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))]);
    final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
          title: const Text('تسجيل مهمة جديدة'),
          content: SizedBox(width: 400, child: SingleChildScrollView(child: Column(children: [
            if (photo != null) Image.file(File(photo.path), height: 160),
            drop<int>('خط الإنتاج', lineId, {for (final l in lines) l['id']: l['name']}, (v) => lineId = v!),
            TextField(controller: eq, decoration: const InputDecoration(labelText: 'المعدة')),
            TextField(controller: desc, decoration: const InputDecoration(labelText: 'وصف العمل')),
            drop<String>('النوع', type, {for (final x in types) x: x}, (v) => type = v!),
            drop<String>('الأولوية', pr, {for (final x in priorities) x: x}, (v) => pr = v!),
            TextButton.icon(icon: const Icon(Icons.event), label: Text(due.toIso8601String().substring(0, 10)), onPressed: () async {
              final d = await showDatePicker(context: c, initialDate: due, firstDate: DateTime(2025), lastDate: DateTime(2035));
              if (d != null) set(() => due = d);
            }),
            Wrap(spacing: 6, children: [
              for (final p in techs)
                FilterChip(label: Text(p['name']), selected: who.contains(p['id']),
                    onSelected: (on) => set(() => on ? who.add(p['id']) : who.remove(p['id']))),
            ]),
          ]))),
          actions: [
            if (error != null) Text(error!, style: const TextStyle(color: red)),
            TextButton(onPressed: saving ? null : () => Navigator.pop(c), child: const Text('إلغاء')),
            FilledButton(onPressed: saving ? null : () async {
              if (eq.text.trim().isEmpty || desc.text.trim().isEmpty) return;
              if (photo != null) {
                set(() { saving = true; error = null; });
                try {
                  photoUrl ??= await uploadPhoto(photo);
                } catch (e) {
                  if (c.mounted) set(() { saving = false; error = 'تعذر رفع الصورة، حاول مرة أخرى'; });
                  return;
                }
              }
              if (c.mounted) Navigator.pop(c, true);
            }, child: Text(saving ? 'جاري الرفع...' : 'حفظ')),
          ],
        )));
    if (ok == true) {
      run(() => addTask({'line': lineId, 'equipment': eq.text.trim(), 'description': desc.text.trim(),
            'type': type, 'priority': pr, 'due': due.toIso8601String().substring(0, 10), 'photo': photoUrl}, who.toList()));
    }
  }

  Widget addButton(String text, [VoidCallback? tap]) => FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: const Color(0xff00a86b), minimumSize: const Size.fromHeight(56)),
      onPressed: tap ?? add, icon: const Icon(Icons.add_box_outlined), label: Text(text, style: const TextStyle(fontSize: 18)));

  int count(String s) => tasks.where((t) => stateName(t) == s).length;
  Widget searchBox(String hint) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(key: ValueKey('$tab'), onChanged: (v) => setState(() => search = v),
          decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search), filled: true, fillColor: card,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))));
  bool matches(Rec t) => '${t['description']} ${t['equipment']} ${t['line']} ${t['techs']}'.contains(search);

  List<Widget> homePage() => [
        Row(children: [
          stat('${count(waiting) + count('متأخرة')}', 'قيد الانتظار', green, Icons.access_time, () => go(1, 4)),
          stat('${count(running)}', 'قيد التنفيذ', amber, Icons.settings, () => go(1, 1)),
          stat('${count(done)}', 'المنفذة', blue, Icons.check_circle_outline, () => go(1, 3)),
        ]),
        box(Column(children: [
          const Icon(Icons.crop_free, size: 110),
          const Text('التسجيل السريع', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const Text('سجّل عطل أو ملاحظة', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 16),
          addButton('تسجيل مهمة جديدة', addWithPhoto),
        ]), pad: const EdgeInsets.all(20)),
      ];

  List<Widget> ordersPage() {
    const names = ['جميع الأوامر', 'قيد التنفيذ', 'متأخرة', 'مكتملة', 'قيد الانتظار'];
    const states = ['', running, 'متأخرة', done, waiting];
    final list = tasks.where((t) => (filter == 0 || stateName(t) == states[filter] || (filter == 4 && isLate(t))) && matches(t)).toList();
    return [chips(names, filter, (i) => setState(() => filter = i)), searchBox('بحث في الأوامر...'),
      ...list.map(order), Text('إجمالي الأوامر: ${list.length}')];
  }

  List<Widget> recordsPage() {
    final list = tasks.where((t) =>
        (kind == 0 || (kind == 1 ? t['type'] == types[0] : t['type'] == types[1])) &&
        (line == 0 || t['line_id'] == line) && matches(t)).toList();
    return [
      chips(const ['جميع السجلات', 'الصيانة الدورية', 'الأعطال'], kind, (i) => setState(() => kind = i)),
      searchBox('البحث في السجلات...'),
      chips(['كل الخطوط', for (final l in lines) l['name']], line == 0 ? 0 : lines.indexWhere((l) => l['id'] == line) + 1,
          (i) => setState(() => line = i == 0 ? 0 : lines[i - 1]['id'])),
      ...list.map(order),
      Row(children: [
        stat('${list.where(isLate).length}', 'متأخرة', red, Icons.error_outline),
        stat('${list.where((t) => stateName(t) == done).length}', 'مكتملة', green, Icons.check_circle_outline),
        stat('${list.length}', 'الكلي', blue, Icons.bar_chart),
      ]),
      addButton('إضافة سجل جديد'),
    ];
  }

  List<Widget> schedulePage() {
    final first = (month.weekday + 1) % 7; // الأسبوع يبدأ السبت
    final length = DateTime(month.year, month.month + 1, 0).day;
    String key(int d) => DateTime(month.year, month.month, d).toIso8601String().substring(0, 10);
    final list = tasks.where((t) => day != null ? t['due'] == day : t['status'] != done && '${t['due']}'.compareTo(iso()) >= 0).toList()
      ..sort((a, b) => '${a['due']}'.compareTo('${b['due']}'));
    return [
      box(Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
          Text(MaterialLocalizations.of(context).formatMonthYear(month), style: const TextStyle(fontSize: 18)),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
        ]),
        GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), children: [
          for (final n in ['سبت', 'أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة'])
            Center(child: FittedBox(child: Text(n))),
          for (var i = 0; i < first; i++) const SizedBox(),
          for (var d = 1; d <= length; d++)
            InkWell(
              onTap: () => setState(() => day = day == key(d) ? null : key(d)),
              child: Container(
                margin: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: day == key(d) ? blue : null, borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.white12)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$d'),
                  if (tasks.any((t) => t['due'] == key(d)))
                    Icon(Icons.circle, size: 7, color: stateColor(tasks.firstWhere((t) => t['due'] == key(d)))),
                ]),
              ),
            ),
        ]),
      ])),
      Text(day == null ? 'المهام القادمة' : 'مهام $day', style: const TextStyle(fontSize: 18)),
      const SizedBox(height: 8),
      ...list.take(20).map(order),
      addButton('إضافة مهمة جديدة', addWithPhoto),
    ];
  }

  List<Widget> reportsPage() {
    final from = iso(-const [30, 90, 180, 365][period]);
    final list = tasks.where((t) => '${t['due']}'.compareTo(from) >= 0).toList();
    int n(String s) => list.where((t) => stateName(t) == s).length;
    final faults = <String, int>{};
    for (final t in list.where((t) => t['type'] == types[1])) {
      faults.update('${t['line']}|${t['equipment']}', (v) => v + 1, ifAbsent: () => 1);
    }
    final byLine = {for (final l in lines) l['name']: list.where((t) => t['line_id'] == l['id'] && t['type'] == types[1]).length};
    final max = byLine.values.fold(1, (a, b) => a > b ? a : b);
    Widget bar(String label, int v, int of, Color c) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 100, child: Text(label, style: const TextStyle(fontSize: 12))),
          Expanded(child: LinearProgressIndicator(value: of == 0 ? 0 : v / of, color: c, backgroundColor: Colors.white10, minHeight: 10)),
          SizedBox(width: 34, child: Text('$v', textAlign: TextAlign.end)),
        ]));
    return [
      Row(children: [
        stat('${list.isEmpty ? 0 : (n(done) * 100 / list.length).round()}%', 'معدل الإنجاز', green, Icons.check_circle_outline),
        stat('${n('متأخرة')}', 'متأخرة', red, Icons.access_time),
        stat('${faults.values.where((v) => v > 1).length}', 'أعطال متكررة', amber, Icons.warning_amber),
        stat('${list.length}', 'إجمالي الأعمال', purple, Icons.build),
      ]),
      chips(const ['آخر شهر', 'آخر 3 أشهر', 'آخر 6 أشهر', 'آخر سنة'], period, (i) => setState(() => period = i)),
      box(Column(children: [
        const Text('المنفذ أسبوعيًا (آخر 4 أسابيع)'),
        for (var w = 3; w >= 0; w--)
          bar('الأسبوع ${4 - w}', history.where((h) => '${h['done_on']}'.compareTo(iso(-7 * w - 7)) > 0 && '${h['done_on']}'.compareTo(iso(-7 * w)) <= 0).length,
              history.length, green),
      ])),
      box(Column(children: [const Text('توزيع الأعمال'),
        bar('منفذة', n(done), list.length, green), bar('قيد التنفيذ', n(running), list.length, blue),
        bar('قيد الانتظار', n(waiting), list.length, amber), bar('متأخرة', n('متأخرة'), list.length, red)])),
      box(Column(children: [const Text('الأعطال حسب الخط'), for (final e in byLine.entries) bar(e.key, e.value, max, blue)])),
      for (final r in reports)
        box(ListTile(title: Text('${r['title']}'), subtitle: Text('${r['start']}')),
            tap: () => showDialog(context: context, builder: (_) => AlertDialog(content: SingleChildScrollView(child: Text('${r['body']}'))))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['السجلات', 'أوامر الشغل والتكليفات', 'الصيانة وأوامر العمل', 'الجدولة', 'التقارير والإحصائيات'];
    const icons = [Icons.description_outlined, Icons.build_outlined, Icons.home, Icons.calendar_month, Icons.bar_chart];
    const labels = ['السجلات', 'الأوامر', 'الرئيسية', 'الجدولة', 'التقارير'];
    final late = tasks.where(isLate).length;
    final pages = [recordsPage, ordersPage, homePage, schedulePage, reportsPage];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bg,
        title: Text(prefs.getString('name') ?? 'م. محمود', style: const TextStyle(fontSize: 17)),
        actions: [
          IconButton(onPressed: () => go(1, 2), icon: Badge(isLabelVisible: late > 0, label: Text('$late'), child: const Icon(Icons.notifications_none))),
          IconButton(onPressed: () => run(load), icon: const Icon(Icons.refresh)),
          IconButton(onPressed: settings, icon: const Icon(Icons.settings_outlined)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => run(load),
        child: ListView(key: ValueKey(tab), padding: const EdgeInsets.all(12), children: [
          if (busy) const LinearProgressIndicator(),
          box(
              Stack(children: [
                PositionedDirectional(end: 0, top: 0, bottom: 0, child: Opacity(opacity: .75, child: Image.asset('assets/plant.jpg', fit: BoxFit.cover))),
                Padding(padding: const EdgeInsets.all(16), child: Row(children: [
                  Icon(icons[tab], color: blue, size: 40),
                  const SizedBox(width: 10),
                  Expanded(child: Text(titles[tab], style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 8, color: Colors.black)]))),
                ])),
              ]),
              pad: EdgeInsets.zero),
          ...pages[tab](),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: card,
        selectedIndex: tab,
        onDestinationSelected: go,
        destinations: [for (var i = 0; i < 5; i++) NavigationDestination(icon: Icon(icons[i]), label: labels[i])],
      ),
    );
  }
}
