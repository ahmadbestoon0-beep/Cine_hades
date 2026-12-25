import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/catalog/collections.dart';
import '../../widgets/common.dart';
import '../../widgets/section_chrome.dart' show NetImage;

/// A collection's cover: the custom picture if it has one, else a collage of its first few
/// posters, else a plain placeholder for an empty collection.
class CollectionCover extends StatelessWidget {
  const CollectionCover({super.key, required this.collection});
  final Collection collection;

  @override
  Widget build(BuildContext context) {
    final cover = collection.coverPath;
    if (cover != null && File(cover).existsSync()) {
      return Image.file(File(cover), fit: BoxFit.cover);
    }
    final posters = [for (final m in collection.items.take(4)) ?m.poster('w500')];
    if (posters.isEmpty) {
      return ColoredBox(
        color: VyseColors.ink.withValues(alpha: .08),
        child: Center(child: Icon(Icons.collections_bookmark_outlined, size: 36, color: VyseColors.textFaint)),
      );
    }
    if (posters.length == 1) return NetImage(url: posters.first, fit: BoxFit.cover);
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2),
      itemCount: 4,
      itemBuilder: (context, i) => i < posters.length
          ? NetImage(url: posters[i], fit: BoxFit.cover)
          : ColoredBox(color: VyseColors.ink.withValues(alpha: .06)),
    );
  }
}

/// Create (no [editing]) or edit a collection: its title, description, cover and visibility.
Future<Collection?> showCollectionEditSheet(BuildContext context, {Collection? editing}) {
  final title = TextEditingController(text: editing?.title);
  final description = TextEditingController(text: editing?.description);
  var visibility = editing?.visibility ?? CollectionVisibility.private;
  File? pickedCover;

  return showModalBottomSheet<Collection>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: VyseColors.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(editing == null ? 'New collection' : 'Edit collection', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 18),
            Center(
              child: GestureDetector(
                onTap: () async {
                  final res = await FilePicker.platform.pickFiles(type: FileType.image);
                  final path = res?.files.single.path;
                  if (path != null) setState(() => pickedCover = File(path));
                },
                child: Stack(children: [
                  Container(
                    width: 96,
                    height: 96,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: VyseColors.ink.withValues(alpha: .06),
                      border: Border.all(color: VyseColors.ink.withValues(alpha: .18)),
                    ),
                    child: pickedCover != null
                        ? Image.file(pickedCover!, fit: BoxFit.cover)
                        : (editing?.coverPath != null && File(editing!.coverPath!).existsSync())
                            ? Image.file(File(editing.coverPath!), fit: BoxFit.cover)
                            : Icon(Icons.add_photo_alternate_outlined, color: VyseColors.textDim, size: 28),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(color: VyseColors.accent, shape: BoxShape.circle, border: Border.all(color: VyseColors.bg, width: 2)),
                      child: const Icon(Icons.edit_rounded, size: 13, color: Colors.black),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Center(child: Text('Cover photo (optional)', style: TextStyle(fontSize: 12, color: VyseColors.textDim))),
            const SizedBox(height: 18),
            TextField(
              controller: title,
              autofocus: editing == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Christopher Nolan Collection'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: description,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description (optional)'),
            ),
            const SizedBox(height: 16),
            const Text('Visibility', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final v in CollectionVisibility.values)
              RadioListTile<CollectionVisibility>(
                value: v,
                groupValue: visibility,
                onChanged: (v) => setState(() => visibility = v!),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(v.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(v.blurb, style: TextStyle(fontSize: 12, color: VyseColors.textDim)),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final t = title.text.trim();
                  if (t.isEmpty) return;
                  final Collection result;
                  if (editing == null) {
                    result = await Collections.create(title: t, description: description.text, visibility: visibility);
                  } else {
                    await Collections.rename(editing.id, title: t, description: description.text);
                    await Collections.setVisibility(editing.id, visibility);
                    result = Collections.of(editing.id) ?? editing;
                  }
                  final cover = pickedCover;
                  if (cover != null) await Collections.setCover(result.id, cover);
                  if (sheet.mounted) Navigator.pop(sheet, Collections.of(result.id) ?? result);
                },
                child: Text(editing == null ? 'Create' : 'Save'),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}
