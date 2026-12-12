import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AgencyFinancialReports extends StatefulWidget {
  const AgencyFinancialReports({
    super.key,
    required this.agentView,
    required this.hostId,
    this.agencyId,
    required this.english,
  });

  final bool agentView;
  final String hostId;
  final String? agencyId;
  final bool english;

  @override
  State<AgencyFinancialReports> createState() => _AgencyFinancialReportsState();
}

class _AgencyFinancialReportsState extends State<AgencyFinancialReports> {
  final db = Supabase.instance.client;
  bool loading = true;
  String period = 'this_month';
  DateTime? customFrom, customTo;
  List<Map<String, dynamic>> rows = [];
  int visibleTransactions = 40;
  Map<String, Map<String, dynamic>> people = {};

  String tr(String ar, String en) => widget.english ? en : ar;

  Map<String, DateTime> _range() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case 'today':
        return {'from': today, 'to': today.add(const Duration(days: 1))};
      case 'yesterday':
        return {'from': today.subtract(const Duration(days: 1)), 'to': today};
      case 'last7':
        return {'from': today.subtract(const Duration(days: 6)), 'to': today.add(const Duration(days: 1))};
      case 'last_month':
        return {'from': DateTime(now.year, now.month - 1, 1), 'to': DateTime(now.year, now.month, 1)};
      case 'this_year':
        return {'from': DateTime(now.year, 1, 1), 'to': DateTime(now.year + 1, 1, 1)};
      case 'last_year':
        return {'from': DateTime(now.year - 1, 1, 1), 'to': DateTime(now.year, 1, 1)};
      case 'custom':
        if (customFrom != null && customTo != null) {
          return {
            'from': DateTime(customFrom!.year, customFrom!.month, customFrom!.day),
            'to': DateTime(customTo!.year, customTo!.month, customTo!.day).add(const Duration(days: 1)),
          };
        }
      default:
        return {'from': DateTime(now.year, now.month, 1), 'to': DateTime(now.year, now.month + 1, 1)};
    }
    return {'from': DateTime(now.year, now.month, 1), 'to': DateTime(now.year, now.month + 1, 1)};
  }

  String _date(dynamic raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (value == null) return '';
    final days = widget.english
        ? ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
        : ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return days[value.weekday - 1] + ' ' +
        value.day.toString().padLeft(2, '0') + '/' +
        value.month.toString().padLeft(2, '0') + '/' +
        value.year.toString() + ' ' +
        value.hour.toString().padLeft(2, '0') + ':' +
        value.minute.toString().padLeft(2, '0');
  }

  num _sum(String key) => rows.fold<num>(
      0, (total, row) => total + (num.tryParse(row[key]?.toString() ?? '') ?? 0));

  String _coins(num value) =>
      value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    try {
      final range = _range();
      final result = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        dynamic query = db.from('agency_gift_earnings').select(
          'gift_event_id,agency_id,host_id,agent_id,eligible_gift_coins,host_share_coins,agent_share_coins,app_share_coins,created_at',
        );
        query = widget.agentView
            ? query.eq('agency_id', widget.agencyId!)
            : query.eq('host_id', widget.hostId);
        query = query
            .gte('created_at', range['from']!.toUtc().toIso8601String())
            .lt('created_at', range['to']!.toUtc().toIso8601String())
            .order('created_at', ascending: false)
            .range(offset, offset + 999);
        final batch = List<Map<String, dynamic>>.from(await query);
        result.addAll(batch);
        if (batch.length < 1000) break;
        offset += 1000;
      }

      final peopleMap = <String, Map<String, dynamic>>{};
      if (widget.agentView && result.isNotEmpty) {
        final ids = result.map((r) => r['host_id'].toString()).toSet().toList();
        for (var i = 0; i < ids.length; i += 100) {
          final chunk = ids.skip(i).take(100).toList();
          final found = await db.from('member_directory')
              .select('user_id,user_code,display_name')
              .inFilter('user_id', chunk);
          for (final person in found) {
            peopleMap[person['user_id'].toString()] = Map<String, dynamic>.from(person);
          }
        }
      }
      if (mounted) {
        setState(() {
          rows = result;
          visibleTransactions = 40;
          people = peopleMap;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> choosePeriod(String? value) async {
    if (value == null) return;
    if (value == 'custom') {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: customFrom != null && customTo != null
            ? DateTimeRange(start: customFrom!, end: customTo!)
            : null,
      );
      if (picked == null) return;
      customFrom = picked.start;
      customTo = picked.end;
    }
    setState(() => period = value);
    await load();
  }

  Widget metric(String label, num value) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF281446),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0x667C3AED)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.white60, fontSize: 10)),
              const SizedBox(height: 5),
              Text(_coins(value), style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.w900, fontSize: 15)),
              Text(tr('عملة', 'coins'), style: const TextStyle(color: Colors.white38, fontSize: 9)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final eligible = _sum('eligible_gift_coins');
    final hostShare = _sum('host_share_coins');
    final agentShare = _sum('agent_share_coins');
    final appShare = _sum('app_share_coins');
    final grouped = <String, List<Map<String, dynamic>>>{};
    if (widget.agentView) {
      for (final row in rows) {
        grouped.putIfAbsent(row['host_id'].toString(), () => []).add(row);
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xE61B1030),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x667C3AED)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.agentView
                ? tr('التقارير المالية للوكالة', 'Agency financial reports')
                : tr('مستحقاتك وسجل الهدايا', 'Your earnings and gift history'),
            style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: period,
            dropdownColor: const Color(0xFF1B1030),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: tr('الفترة', 'Period'),
              labelStyle: const TextStyle(color: Colors.white70),
              enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
            ),
            items: [
              DropdownMenuItem(value: 'today', child: Text(tr('اليوم', 'Today'))),
              DropdownMenuItem(value: 'yesterday', child: Text(tr('أمس', 'Yesterday'))),
              DropdownMenuItem(value: 'last7', child: Text(tr('آخر 7 أيام', 'Last 7 days'))),
              DropdownMenuItem(value: 'this_month', child: Text(tr('هذا الشهر', 'This month'))),
              DropdownMenuItem(value: 'last_month', child: Text(tr('الشهر السابق', 'Previous month'))),
              DropdownMenuItem(value: 'this_year', child: Text(tr('هذه السنة', 'This year'))),
              DropdownMenuItem(value: 'last_year', child: Text(tr('السنة السابقة', 'Last year'))),
              DropdownMenuItem(value: 'custom', child: Text(tr('نطاق مخصص', 'Custom range'))),
            ],
            onChanged: loading ? null : choosePeriod,
          ),
          const SizedBox(height: 10),
          Text(
            tr('يُحتسب حالياً كل ما يستلمه المضيف من هدايا أثناء عضويته الفعالة بالوكالة.','Currently counts every gift a host receives while actively in the agency.'),
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
          const SizedBox(height: 6),
          if (loading)
            const Center(child: Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator()))
          else ...[
            if (widget.agentView) ...[
              Row(children: [
                metric(tr('الهدايا المؤهلة', 'Eligible gifts'), eligible),
                metric(tr('حصة المضيفين', 'Hosts share'), hostShare),
              ]),
              Row(children: [
                metric(tr('حصة الوكيل', 'Agent share'), agentShare),
                metric(tr('حصة التطبيق', 'App share'), appShare),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  tr('مضيفون لديهم هدايا: ', 'Hosts with gifts: ') + grouped.length.toString() + ' • ' +
                      tr('عدد العمليات: ', 'Gift transactions: ') + rows.length.toString(),
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ),
              const SizedBox(height: 8),
              Text(tr('تفصيل المضيفين', 'Host breakdown'), style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.bold)),
              if (grouped.isEmpty)
                Text(tr('لا توجد هدايا مؤهلة ضمن هذه الفترة.', 'No eligible gifts in this period.'), style: const TextStyle(color: Colors.white60)),
              ...grouped.entries.map((entry) {
                final person = people[entry.key];
                final gifts = entry.value.fold<num>(0, (s, r) => s + (num.tryParse(r['eligible_gift_coins'].toString()) ?? 0));
                final share = entry.value.fold<num>(0, (s, r) => s + (num.tryParse(r['host_share_coins'].toString()) ?? 0));
                final agent = entry.value.fold<num>(0, (s, r) => s + (num.tryParse(r['agent_share_coins'].toString()) ?? 0));
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text((person?['display_name'] ?? entry.key).toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: Text('ID ' + (person?['user_code'] ?? '').toString() + ' • ' + tr('هدايا', 'Gifts') + ': ' + _coins(gifts), style: const TextStyle(color: Colors.white60, fontSize: 11)),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_coins(share), style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.bold)),
                      Text(tr('حصة الوكيل', 'Agent') + ': ' + _coins(agent), style: const TextStyle(color: Colors.white54, fontSize: 9)),
                    ],
                  ),
                );
              }),
            ] else ...[
              Row(children: [
                metric(tr('قيمة الهدايا', 'Gift value'), eligible),
                metric(tr('مستحقاتك 40%', 'Your 40% share'), hostShare),
              ]),
              Text(
                tr('هذه حصص مسجلة للتقارير فقط. رصيد العملات لا يتغير، ولا يتم صرف 40/30/30 قبل اعتماد قواعد التسوية.', 'These are report-only gift shares. Wallet balances are unchanged; no 40/30/30 payout is made until settlement rules are confirmed.'),
                style: const TextStyle(color: Colors.white54, fontSize: 10),
              ),
            ],
            const Divider(color: Colors.white24, height: 20),
            Text(tr('سجل العمليات', 'Transaction history'), style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.bold)),
            if (rows.isEmpty)
              Text(tr('لا توجد عمليات في الفترة المحددة.', 'No transactions in the selected period.'), style: const TextStyle(color: Colors.white60)),
            ...rows.take(visibleTransactions).map((row) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    widget.agentView
                        ? (people[row['host_id'].toString()]?['display_name'] ?? tr('مضيف', 'Host')).toString()
                        : tr('هدية مستلمة', 'Gift received') + ' • ' + _coins(num.tryParse(row['eligible_gift_coins'].toString()) ?? 0) + ' ' + tr('عملة', 'coins'),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  subtitle: Text(_date(row['created_at']), style: const TextStyle(color: Colors.white54, fontSize: 10)),
                  trailing: Text(
                    _coins(num.tryParse(row[widget.agentView ? 'agent_share_coins' : 'host_share_coins'].toString()) ?? 0),
                    style: const TextStyle(color: Color(0xFFFFD778), fontWeight: FontWeight.bold),
                  ),
                )),
            if (rows.length > visibleTransactions)
              TextButton.icon(
                onPressed: loading ? null : () => setState(() {
                  visibleTransactions = (visibleTransactions + 40).clamp(0, rows.length).toInt();
                }),
                icon: const Icon(Icons.expand_more),
                label: Text(tr('عرض 40 عملية إضافية', 'Show 40 more transactions')),
              ),
            TextButton.icon(onPressed: loading ? null : load, icon: const Icon(Icons.refresh), label: Text(tr('تحديث التقارير', 'Refresh reports'))),
          ],
        ],
      ),
    );
  }
}