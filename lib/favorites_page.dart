import 'package:flutter/material.dart';

import 'alarm.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({
    super.key,
    required this.alarms,
    required this.favorites,
    required this.onChanged,
  });

  final List<Alarm> alarms;
  final Set<String> favorites;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final _search = TextEditingController();
  late final Set<String> _favorites = {...widget.favorites};

  /// Stationer uden alarmer skal også kunne ses, så favoritterne vises
  /// for sig og ikke ud fra alarmerne.
  late final Set<String> _seen = {
    for (final a in widget.alarms)
      if (a.station.isNotEmpty) a.stationKey,
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String key) {
    setState(() {
      if (!_favorites.remove(key)) _favorites.add(key);
    });
    widget.onChanged({..._favorites});
  }

  void _addTyped(String station) {
    _search.clear();
    _toggle(anyBeredskabKey(station));
  }

  @override
  Widget build(BuildContext context) {
    final typed = _search.text.trim();
    final query = typed.toLowerCase();

    List<String> matching(Iterable<String> keys) =>
        keys.where((k) => k.toLowerCase().contains(query)).toList()..sort(
          (a, b) =>
              _station(a).toLowerCase().compareTo(_station(b).toLowerCase()),
        );

    final favorites = matching(_favorites);
    final others = matching(_seen.difference(_favorites));
    final known = {
      ..._seen,
      ..._favorites,
    }.any((k) => _station(k).toLowerCase() == query);

    return Scaffold(
      appBar: AppBar(title: const Text('Favoritstationer')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Søg eller skriv en station',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (typed.isNotEmpty && !known)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text('Tilføj "$typed"'),
                      subtitle: const Text(
                        'Navnet skal være det samme som i ODIN',
                      ),
                      onTap: () => _addTyped(typed),
                    ),
                  if (favorites.isNotEmpty) const _Header('Dine favoritter'),
                  for (final key in favorites) _tile(key, favorite: true),
                  if (others.isNotEmpty)
                    const _Header('Stationer fra de gemte alarmer'),
                  for (final key in others) _tile(key, favorite: false),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String key, {required bool favorite}) {
    final station = _station(key);
    final beredskab = key.substring(0, key.indexOf('|'));
    return ListTile(
      title: Text(station.isEmpty ? 'Uden station' : station),
      subtitle: Text(beredskab.isEmpty ? 'Alle beredskaber' : beredskab),
      trailing: Icon(
        favorite ? Icons.star : Icons.star_border,
        semanticLabel: favorite ? 'Favorit' : 'Ikke favorit',
      ),
      onTap: () => _toggle(key),
    );
  }
}

String _station(String key) => key.substring(key.indexOf('|') + 1);

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}
