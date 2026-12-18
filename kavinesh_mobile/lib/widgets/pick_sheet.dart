import 'package:flutter/material.dart';

/// Searchable bottom-sheet picker. Returns the chosen item (a Map) or null.
Future<Map?> pickFromList(BuildContext context, {required String title, required List items, required String labelKey, String? subKey}) {
  return showModalBottomSheet<Map>(
    context: context,
    isScrollControlled: true,
    builder: (c) {
      String q = '';
      return StatefulBuilder(builder: (c, setS) {
        final list = items.where((e) => '${(e as Map)[labelKey]}'.toLowerCase().contains(q.toLowerCase())).toList();
        return SizedBox(
          height: MediaQuery.of(c).size.height * 0.8,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
            child: Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 6), child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: TextField(autofocus: false, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search'), onChanged: (v) => setS(() => q = v)),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final m = list[i] as Map;
                    return ListTile(
                      title: Text('${m[labelKey]}'),
                      subtitle: subKey == null || '${m[subKey] ?? ''}'.isEmpty ? null : Text('${m[subKey]}'),
                      onTap: () => Navigator.pop(c, m),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      });
    },
  );
}
