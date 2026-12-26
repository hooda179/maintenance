import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;
import 'package:postgres/postgres.dart';
import 'package:shared_preferences/shared_preferences.dart';

const waiting = 'قيد الانتظار', running = 'جاري التنفيذ', done = 'تم الإنجاز';
const priorities = ['عاجلة جدًا', 'مرتفعة', 'متوسطة', 'منخفضة'];
const types = ['وقائي', 'تصحيحي', 'تحسين', 'أعمال أخرى'];
typedef Rec = Map<String, dynamic>;

late SharedPreferences prefs;
List<Rec> tasks = [], lines = [], techs = [], history = [], reports = [];

String iso([int days = 0]) => DateTime.now().add(Duration(days: days)).toIso8601String().substring(0, 10);
bool isLate(Rec t) => t['status'] != done && '${t['due']}'.compareTo(iso()) < 0;

Future<T> db<T>(Future<T> Function(Connection c) job) async {
  final u = Uri.parse(prefs.getString('url') ?? '');
  final i = u.userInfo.indexOf(':');
  final c = await Connection.open(
    Endpoint(host: u.host, port: u.port, database: u.pathSegments.first,
        username: Uri.decodeComponent(u.userInfo.substring(0, i)),
        password: Uri.decodeComponent(u.userInfo.substring(i + 1))),
    settings: const ConnectionSettings(sslMode: SslMode.require),
  );
  try {
    return await job(c);
  } finally {
    await c.close();
  }
}

Future<List<Rec>> q(Session s, String sql, [Rec? p]) async =>
    (await s.execute(Sql.named(sql), parameters: p)).map((r) => r.toColumnMap()).toList();

Future<void> load() => db((c) async {
      lines = await q(c, 'SELECT id,name FROM production_lines WHERE active=1 ORDER BY id');
      techs = await q(c, 'SELECT id,name FROM technicians WHERE active=1 ORDER BY id');
      final who = await q(c, 'SELECT a.task_id,p.name FROM task_assignments a JOIN technicians p ON p.id=a.technician_id');
      tasks = await q(c, 'SELECT t.*,l.name AS line FROM maintenance_tasks t JOIN production_lines l ON l.id=t.line_id WHERE t.deleted=0 ORDER BY t.id DESC');
      for (final t in tasks) {
        t['techs'] = who.where((w) => w['task_id'] == t['id']).map((w) => w['name']).join('، ');
      }
      history = await q(c, 'SELECT h.done_on,h.task_id,h.work,h.technicians FROM work_history h JOIN maintenance_tasks t ON t.id=h.task_id WHERE t.deleted=0');
      reports = await q(c, 'SELECT title,body,start FROM reports ORDER BY start DESC LIMIT 5');
    });

Future<void> addTask(Rec data, List<int> who) => db((c) => c.runTx((s) async {
      final id = (await q(s,
              'INSERT INTO maintenance_tasks(created,line_id,equipment,description,type,priority,due,status,notes,photo_url) '
              'VALUES(@created,@line,@equipment,@description,@type,@priority,@due,@status,\'\',@photo) RETURNING id',
              {...data, 'created': iso(), 'status': waiting}))
          .first['id'];
      for (final w in who) {
        await q(s, 'INSERT INTO task_assignments VALUES(@t,@w)', {'t': id, 'w': w});
      }
    }));

Future<String> uploadPhoto(XFile photo) async {
  final base = (prefs.getString('worker') ?? '').replaceFirst(RegExp(r'/+$'), '');
  final png = photo.path.toLowerCase().endsWith('.png');
  final r = await http
      .put(Uri.parse('$base/upload'),
          headers: {
            'Authorization': 'Bearer ${prefs.getString('token') ?? ''}',
            'Content-Type': png ? 'image/png' : 'image/jpeg',
          },
          body: await photo.readAsBytes())
      .timeout(const Duration(seconds: 60));
  if (r.statusCode != 200) throw Exception('upload ${r.statusCode}');
  return r.body;
}

Future<void> saveAfterPhoto(int id, XFile photo) async {
  final url = await uploadPhoto(photo);
  await db((c) => q(c, 'UPDATE maintenance_tasks SET photo_after_url=@u WHERE id=@id', {'u': url, 'id': id}));
}

Future<void> start(int id, String old) => db((c) => c.runTx((s) async {
      await q(s, 'UPDATE maintenance_tasks SET status=@s WHERE id=@id', {'s': running, 'id': id});
      await q(s, 'INSERT INTO task_updates(task_id,at,note) VALUES(@id,@at,@n)',
          {'id': id, 'at': DateTime.now().toIso8601String().substring(0, 19).replaceFirst('T', ' '), 'n': 'تغيير الحالة: $old ← $running'});
    }));

Future<void> complete(int id, String work, String who, List<int> added) => db((c) => c.runTx((s) async {
      for (final w in added) {
        await q(s, 'INSERT INTO task_assignments VALUES(@t,@w)', {'t': id, 'w': w});
      }
      await q(s, 'INSERT INTO work_history(task_id,done_on,work,technicians,receipt,"full") VALUES(@id,@d,@w,@who,\'\',1)',
          {'id': id, 'd': iso(), 'w': work, 'who': who});
      await q(s, 'UPDATE maintenance_tasks SET status=@s WHERE id=@id', {'s': done, 'id': id});
    }));
