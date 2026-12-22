import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/photo_picker.dart';
import '../../core/theme.dart';
import '../../state/app_scope.dart';
import 'common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Фото отеля в форме: добавление из галереи или с камеры, замена, порядок, обложка, удаление.
/// Фото загружается на сервер сразу после выбора; в форму попадает ссылка /media/….
class PhotoGridField extends StatefulWidget {
  const PhotoGridField({super.key, required this.photos, required this.onChanged, this.max = 8, this.seed = 0});

  final List<String> photos;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final int seed;

  @override
  State<PhotoGridField> createState() => _PhotoGridFieldState();
}

class _PhotoGridFieldState extends State<PhotoGridField> {
  int _uploading = 0;

  List<String> get _photos => widget.photos;

  Future<List<String>> _upload(List<Uint8List> files) async {
    final api = AppScope.api(context);
    setState(() => _uploading += files.length);
    final urls = <String>[];
    try {
      for (final bytes in files) {
        urls.add(await api.uploadHotelPhoto(bytes));
        if (mounted) setState(() => _uploading--);
      }
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = 0);
    }
    return urls;
  }

  Future<void> _add(PhotoSource source) async {
    final free = widget.max - _photos.length;
    try {
      final files = source == PhotoSource.camera
          ? [?await PhotoPicker.instance.pickOne(source: PhotoSource.camera)]
          : await PhotoPicker.instance.pickMany(limit: free);
      if (files.isEmpty || !mounted) return;
      final urls = await _upload(files.take(free).toList());
      if (urls.isNotEmpty) widget.onChanged([..._photos, ...urls].take(widget.max).toList());
    } catch (e) {
      if (mounted) showMessage(context, tr('Не удалось открыть фото: {0}', [e]), error: true);
    }
  }

  Future<void> _replace(int index, PhotoSource source) async {
    try {
      final bytes = await PhotoPicker.instance.pickOne(source: source);
      if (bytes == null || !mounted) return;
      final urls = await _upload([bytes]);
      if (urls.isEmpty) return;
      final next = [..._photos]..[index] = urls.first;
      widget.onChanged(next);
    } catch (e) {
      if (mounted) showMessage(context, tr('Не удалось открыть фото: {0}', [e]), error: true);
    }
  }

  void _move(int from, int to) {
    if (to < 0 || to >= _photos.length) return;
    final next = [..._photos];
    final item = next.removeAt(from);
    next.insert(to, item);
    widget.onChanged(next);
  }

  Future<void> _askSource(void Function(PhotoSource) then) async {
    final source = await showModalBottomSheet<PhotoSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Выбрать из галереи')),
              onTap: () => Navigator.pop(context, PhotoSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Сделать фото')),
              onTap: () => Navigator.pop(context, PhotoSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source != null) then(source);
  }

  Future<void> _actions(int index) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index > 0)
              ListTile(
                leading: const Icon(Icons.star_outline_rounded),
                title: Text(tr('Сделать обложкой')),
                onTap: () => Navigator.pop(context, 'cover'),
              ),
            if (index > 0)
              ListTile(
                leading: const Icon(Icons.arrow_back_rounded),
                title: Text(tr('Переместить левее')),
                onTap: () => Navigator.pop(context, 'left'),
              ),
            if (index < _photos.length - 1)
              ListTile(
                leading: const Icon(Icons.arrow_forward_rounded),
                title: Text(tr('Переместить правее')),
                onTap: () => Navigator.pop(context, 'right'),
              ),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: Text(tr('Заменить фото')),
              onTap: () => Navigator.pop(context, 'replace'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
              title: Text(tr('Удалить'), style: TextStyle(color: AppColors.red)),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case 'cover':
        _move(index, 0);
      case 'left':
        _move(index, index - 1);
      case 'right':
        _move(index, index + 1);
      case 'replace':
        await _askSource((s) => _replace(index, s));
      case 'delete':
        widget.onChanged([..._photos]..removeAt(index));
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final canAdd = _photos.length < widget.max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(tr('Фото отеля'), style: Theme.of(context).textTheme.titleMedium)),
            Text(
              tr('{0} из {1} · первое — обложка', [_photos.length, widget.max]),
              style: TextStyle(color: palette.textSecondary, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final cols = constraints.maxWidth > 520 ? 3 : 2;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            final h = w / 1.6;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, url) in _photos.indexed)
                  SizedBox(
                    width: w,
                    child: Semantics(
                      button: true,
                      excludeSemantics: true,
                      label: tr('Фото {0}{1}. Действия', [i + 1, i == 0 ? ', обложка' : '']),
                      child: GestureDetector(
                        onTap: () => _actions(i),
                        child: HotelCover(
                          seed: widget.seed + i,
                          photo: url,
                          height: h,
                          radius: 16,
                          child: Stack(
                            children: [
                              if (i == 0)
                                Positioned(
                                  left: 8,
                                  top: 8,
                                  child: StatusBadge(
                                    label: tr('Обложка'),
                                    color: AppColors.yellow,
                                    textColor: AppColors.onYellow,
                                  ),
                                ),
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: CircleAvatar(
                                  radius: 15,
                                  backgroundColor: Colors.white,
                                  child: Icon(Icons.more_horiz_rounded, size: 18, color: AppColors.onYellow),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_uploading > 0)
                  SizedBox(
                    width: w,
                    height: h,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(16)),
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                  ),
                if (canAdd && _uploading == 0)
                  SizedBox(
                    width: w,
                    height: h,
                    child: Material(
                      color: palette.gray,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _askSource(_add),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 28, color: palette.ink),
                            const SizedBox(height: 4),
                            Text(
                              tr('Добавить фото'),
                              style: TextStyle(fontWeight: FontWeight.w700, color: palette.ink),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
