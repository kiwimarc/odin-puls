import 'dart:async';

import 'package:flutter/material.dart';

import 'alarm.dart';
import 'favorites_page.dart';
import 'odin_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.service});

  final OdinService service;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _interval = Duration(minutes: 1);

  List<Alarm> _alarms = [];
  Set<String> _favorites = {};
  DateTime? _updated;
  bool _hideRoutine = false;
  bool _onlyFavorites = false;
  bool _ready = false;
  bool _loading = false;
  bool _failed = false;
  String? _beredskab;
  String _query = '';

  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _resume, onHide: _pause);
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final stored = await widget.service.loadStored();
    final settings = await widget.service.loadSettings();
    if (!mounted) return;
    setState(() {
      _alarms = stored.alarms;
      _updated = stored.updated;
      _favorites = settings.favorites;
      _hideRoutine = settings.hideRoutine;
      _onlyFavorites = settings.onlyFavorites;
      _ready = true;
    });
    _resume();
  }

  void _resume() {
    // Vent på de gemte alarmer, ellers ville de blive overskrevet.
    if (!_ready) return;
    _timer?.cancel();
    _timer = Timer.periodic(_interval, (_) => _refresh());
    _refresh();
  }

  void _pause() => _timer?.cancel();

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final fresh = await widget.service.fetch();
      final merged = OdinService.merge(fresh, _alarms);
      final now = DateTime.now();
      await widget.service.store(merged, now);
      if (!mounted) return;
      setState(() {
        _alarms = merged;
        _updated = now;
        _failed = false;
      });
    } on Exception catch (e) {
      debugPrint('ODIN kunne ikke hentes: $e');
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _saveSettings() => widget.service.saveSettings(
    favorites: _favorites,
    hideRoutine: _hideRoutine,
    onlyFavorites: _onlyFavorites,
  );

  bool _isFavorite(Alarm alarm) => alarm.favoriteKeys(_favorites).isNotEmpty;

  void _toggleFavorite(Alarm alarm) {
    setState(() {
      final keys = alarm.favoriteKeys(_favorites);
      if (keys.isEmpty) {
        _favorites.add(alarm.stationKey);
      } else {
        _favorites.removeAll(keys);
      }
    });
    _saveSettings();
  }

  void _openFavorites() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => FavoritesPage(
        alarms: _alarms,
        favorites: _favorites,
        onChanged: (favorites) {
          setState(() => _favorites = favorites);
          _saveSettings();
        },
      ),
    ),
  );

  List<Alarm> get _visible {
    final query = _query.trim().toLowerCase();
    return _alarms.where((a) {
      if (_hideRoutine && a.kind == AlarmKind.routine) return false;
      if (_onlyFavorites && !_isFavorite(a)) return false;
      if (_beredskab != null && a.beredskab != _beredskab) return false;
      return '${a.message} ${a.station} ${a.beredskab}'.toLowerCase().contains(
        query,
      );
    }).toList();
  }

  Future<void> _pickBeredskab() async {
    final names = {for (final a in _alarms) a.beredskab}.toList()..sort();
    // Tom streng betyder "alle"; null betyder at arket blev lukket.
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView(
        children: [
          for (final name in ['', ...names])
            ListTile(
              title: Text(name.isEmpty ? 'Alle beredskaber' : name),
              selected: name == (_beredskab ?? ''),
              onTap: () => Navigator.pop(context, name),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _beredskab = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ODIN Puls'),
        actions: [
          IconButton(
            tooltip: 'Vælg favoritstationer',
            onPressed: _ready ? _openFavorites : null,
            icon: const Icon(Icons.star),
          ),
          IconButton(
            tooltip: 'Opdatér',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: SizedBox(
            height: 4,
            child: _loading ? const LinearProgressIndicator() : null,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Søg station, beredskab eller melding',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 8,
                children: [
                  FilterChip(
                    label: Text(_beredskab ?? 'Alle beredskaber'),
                    selected: _beredskab != null,
                    onSelected: (_) => _pickBeredskab(),
                  ),
                  FilterChip(
                    label: const Text('Favoritter'),
                    selected: _onlyFavorites,
                    onSelected: (v) {
                      setState(() => _onlyFavorites = v);
                      _saveSettings();
                    },
                  ),
                  FilterChip(
                    label: const Text('Skjul eftersyn'),
                    selected: _hideRoutine,
                    onSelected: (v) {
                      setState(() => _hideRoutine = v);
                      _saveSettings();
                    },
                  ),
                ],
              ),
            ),
            if (_failed) _ErrorBar(updated: _updated),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: visible.isEmpty ? 1 : visible.length,
                  itemBuilder: (context, i) => visible.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(_emptyText, textAlign: TextAlign.center),
                        )
                      : _AlarmTile(
                          alarm: visible[i],
                          favorite: _isFavorite(visible[i]),
                          onFavorite: () => _toggleFavorite(visible[i]),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Kilde: www.odin.dk/112puls'
                '${_updated == null ? '' : ' · hentet ${formatTime(_updated!)}'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _emptyText {
    if (_alarms.isNotEmpty) return 'Ingen alarmer passer til dine filtre.';
    return _failed ? 'Ingen gemte alarmer endnu.' : 'Henter alarmer …';
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.updated});

  final DateTime? updated;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: colors.errorContainer,
      child: Text(
        updated == null
            ? 'Kan ikke få forbindelse til ODIN. Prøver igen hvert minut.'
            : 'Kan ikke få forbindelse til ODIN. '
                  'Viser alarmer hentet ${formatTime(updated!)}.',
        style: TextStyle(color: colors.onErrorContainer),
      ),
    );
  }
}

class _AlarmTile extends StatelessWidget {
  const _AlarmTile({
    required this.alarm,
    required this.favorite,
    required this.onFavorite,
  });

  final Alarm alarm;
  final bool favorite;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (alarm.kind) {
      AlarmKind.fire => (Icons.local_fire_department, Colors.deepOrange),
      AlarmKind.rescue => (Icons.car_crash, Colors.blue),
      AlarmKind.pollution => (Icons.water_drop, Colors.teal),
      AlarmKind.gas => (Icons.propane_tank, Colors.amber),
      AlarmKind.routine => (Icons.fact_check, Colors.grey),
      AlarmKind.other => (Icons.notifications, Colors.blueGrey),
    };
    final place = [
      if (alarm.station.isNotEmpty) alarm.station,
      alarm.beredskab,
    ].join(' · ');

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(alarm.message),
      subtitle: Text(
        alarm.time == null ? place : '$place\n${formatTime(alarm.time!)}',
      ),
      isThreeLine: alarm.time != null,
      trailing: IconButton(
        tooltip: favorite ? 'Fjern favoritstation' : 'Gør til favoritstation',
        onPressed: onFavorite,
        icon: Icon(favorite ? Icons.star : Icons.star_border),
      ),
    );
  }
}

String formatTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final clock = 'kl. ${two(t.hour)}.${two(t.minute)}';
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return today ? 'i dag $clock' : '${t.day}/${t.month} $clock';
}
