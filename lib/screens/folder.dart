import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:page_flip/page_flip.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double _slotWidth = 140;
const double _slotAspectRatio = 0.95;
const double _gridSpacing = 12;
const double _pagePaddingValue = 18;
const double _pageGap = 18;
const int _rowsPerPageColumn = 3;

double get _slotHeight => _slotWidth / _slotAspectRatio;
double get _columnInnerWidth => (_slotWidth * 2) + _gridSpacing;
double get _columnOuterWidth => _columnInnerWidth + (_pagePaddingValue * 2);
double get _columnInnerHeight =>
    (_slotHeight * _rowsPerPageColumn) + _gridSpacing * (_rowsPerPageColumn - 1);
double get _columnOuterHeight => _columnInnerHeight + (_pagePaddingValue * 2);
double get _spreadBaseWidth => _columnOuterWidth * 2 + _pageGap;
double get _spreadBaseHeight => _columnOuterHeight;

const EdgeInsets _pagePadding = EdgeInsets.all(_pagePaddingValue);
const String _layoutStorageKey = 'album_layout_v1';

void main() {
  runApp(const AlbumApp());
}

class AlbumApp extends StatelessWidget {
  const AlbumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monthly Photo Album',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.grey, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFF8D6E63),
      ),
      home: const AlbumBook(),
    );
  }
}

class AlbumBook extends StatefulWidget {
  const AlbumBook({super.key});

  @override
  State<AlbumBook> createState() => _AlbumBookState();
}

class _AlbumBookState extends State<AlbumBook> {
  final GlobalKey<PageFlipWidgetState> _pageFlipKey = GlobalKey<PageFlipWidgetState>();
  late final List<AlbumMonth> _months = _generateAlbumMonths();
  late final List<ValueNotifier<int>> _monthSignals =
      List<ValueNotifier<int>>.generate(_months.length, (_) => ValueNotifier<int>(0));
  SharedPreferences? _prefs;
  bool _isPhotoDragging = false;

  @override
  void initState() {
    super.initState();
    _initPersistence();
  }

  void _handlePhotoDragState(bool isDragging) {
    if (_isPhotoDragging == isDragging) return;
    setState(() {
      _isPhotoDragging = isDragging;
    });
  }

  Future<void> _initPersistence() async {
    _prefs ??= await SharedPreferences.getInstance();
    await _loadSavedLayout();
  }

  Future<void> _loadSavedLayout() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final raw = prefs.getString(_layoutStorageKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < _months.length && i < decoded.length; i++) {
          final entry = decoded[i];
          if (entry is! Map) continue;
          final mapEntry = entry.cast<String, dynamic>();
          final left = _extractStringList(mapEntry['left'], _months[i].leftPhotos.length);
          final right = _extractStringList(mapEntry['right'], _months[i].rightPhotos.length);
          if (left != null) {
            _months[i].leftPhotos.setAll(0, left);
          }
          if (right != null) {
            _months[i].rightPhotos.setAll(0, right);
          }
        }
        for (final signal in _monthSignals) {
          signal.value = signal.value + 1;
        }
      });
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Failed to load saved layout: $error');
      }
    }
  }

  List<String>? _extractStringList(dynamic data, int expectedLength) {
    if (data is List && data.length == expectedLength && data.every((element) => element is String)) {
      return List<String>.from(data);
    }
    return null;
  }

  Future<void> _saveLayout() async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      final payload = _months
          .map(
            (month) => {
              'left': List<String>.from(month.leftPhotos),
              'right': List<String>.from(month.rightPhotos),
            },
          )
          .toList();
      await prefs.setString(_layoutStorageKey, jsonEncode(payload));
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Failed to save layout: $error');
      }
    }
  }

  @override
  void dispose() {
    for (final notifier in _monthSignals) {
      notifier.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Icon(Icons.photo_album_outlined, size: 28, color: Colors.black54),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Icon(Icons.swap_horiz, size: 28, color: Colors.black45),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final double widthRatio = constraints.maxWidth > 0
                    ? math.min(1.0, constraints.maxWidth / _spreadBaseWidth)
                    : 0.0;
                final double heightRatio = constraints.maxHeight > 0
                    ? math.min(1.0, constraints.maxHeight / _spreadBaseHeight)
                    : 0.0;
                final double scale = math.min(widthRatio, heightRatio);
                final double targetWidth = _spreadBaseWidth * (scale > 0 ? scale : 1.0);
                final double targetHeight = _spreadBaseHeight * (scale > 0 ? scale : 1.0);

                return Center(
                  child: SizedBox(
                    width: targetWidth,
                    height: targetHeight,
                    child: RawGestureDetector(
                      gestures: _isPhotoDragging
                          ? <Type, GestureRecognizerFactory>{
                              _DragBlockerGestureRecognizer:
                                  GestureRecognizerFactoryWithHandlers<
                                      _DragBlockerGestureRecognizer>(
                                () => _DragBlockerGestureRecognizer(),
                                (_DragBlockerGestureRecognizer instance) {},
                              ),
                            }
                          : const <Type, GestureRecognizerFactory>{},
                      behavior: HitTestBehavior.deferToChild,
                      child: PageFlipWidget(
                        key: _pageFlipKey,
                        backgroundColor: Colors.white,
                        children: List.generate(
                          _months.length,
                          (index) {
                            final month = _months[index];
                            return AlbumSpread(
                              month: month,
                              monthIndex: index,
                              onPhotoDropped: (photoData, targetIsLeft, targetIndex) {
                                _handlePhotoDrop(
                                  monthIndex: index,
                                  data: photoData,
                                  targetIsLeft: targetIsLeft,
                                  targetIndex: targetIndex,
                                );
                              },
                              onDragStateChanged: _handlePhotoDragState,
                              updateSignal: _monthSignals[index],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  void _handlePhotoDrop({
    required int monthIndex,
    required PhotoDragData data,
    required bool targetIsLeft,
    required int targetIndex,
  }) {
    final month = _months[monthIndex];
    final sourceList = data.isLeft ? month.leftPhotos : month.rightPhotos;
    final targetList = targetIsLeft ? month.leftPhotos : month.rightPhotos;

    if (sourceList == targetList) {
      if (data.photoIndex == targetIndex) return;
      final temp = sourceList[data.photoIndex];
      sourceList[data.photoIndex] = sourceList[targetIndex];
      sourceList[targetIndex] = temp;
    } else {
      final temp = sourceList[data.photoIndex];
      sourceList[data.photoIndex] = targetList[targetIndex];
      targetList[targetIndex] = temp;
    }
    _monthSignals[monthIndex].value = _monthSignals[monthIndex].value + 1;
    unawaited(_saveLayout());
  }

}

class AlbumSpread extends StatelessWidget {
  const AlbumSpread({
    super.key,
    required this.month,
    required this.monthIndex,
    required this.onPhotoDropped,
    required this.onDragStateChanged,
    required this.updateSignal,
  });

  final AlbumMonth month;
  final int monthIndex;
  final void Function(PhotoDragData data, bool targetIsLeft, int targetIndex) onPhotoDropped;
  final ValueChanged<bool> onDragStateChanged;
  final ValueListenable<int> updateSignal;

  BoxDecoration _pageDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: updateSignal,
      builder: (context, _, __) {
        return Row(
          children: [
            Expanded(
              child: Container(
                decoration: _pageDecoration(),
                padding: _pagePadding,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: 6,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: _gridSpacing,
                    mainAxisSpacing: _gridSpacing,
                    childAspectRatio: _slotAspectRatio,
                  ),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return MonthLabelBox(month: month);
                    }
                    final photoIndex = index - 1;
                    return _ReorderablePhotoSlot(
                      imageUrl: month.leftPhotos[photoIndex],
                      dragData: PhotoDragData(
                        monthIndex: monthIndex,
                        isLeft: true,
                        photoIndex: photoIndex,
                      ),
                      targetIndex: photoIndex,
                      targetIsLeft: true,
                      onAccept: onPhotoDropped,
                      onDragStateChanged: onDragStateChanged,
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: _pageGap),
            Expanded(
              child: Container(
                decoration: _pageDecoration(),
                padding: _pagePadding,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: 6,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: _gridSpacing,
                    mainAxisSpacing: _gridSpacing,
                    childAspectRatio: _slotAspectRatio,
                  ),
                  itemBuilder: (context, index) {
                    return _ReorderablePhotoSlot(
                      imageUrl: month.rightPhotos[index],
                      dragData: PhotoDragData(
                        monthIndex: monthIndex,
                        isLeft: false,
                        photoIndex: index,
                      ),
                      targetIndex: index,
                      targetIsLeft: false,
                      onAccept: onPhotoDropped,
                      onDragStateChanged: onDragStateChanged,
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class MonthLabelBox extends StatelessWidget {
  const MonthLabelBox({super.key, required this.month});

  final AlbumMonth month;

  @override
  Widget build(BuildContext context) {
    final colors = monthGradients[(month.order - 1) % monthGradients.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Text(
          month.name,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class PhotoSlot extends StatelessWidget {
  const PhotoSlot({super.key, required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(16);
    return ClipRRect(
      borderRadius: borderRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(color: Colors.black12, width: 1.4),
        ),
        child: Image.network(
          imageUrl,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            return const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.black45),
            );
          },
        ),
      ),
    );
  }
}

class AlbumMonth {
  const AlbumMonth({
    required this.name,
    required this.order,
    required this.leftPhotos,
    required this.rightPhotos,
  });

  final String name;
  final int order;
  final List<String> leftPhotos;
  final List<String> rightPhotos;
}

class PhotoDragData {
  const PhotoDragData({
    required this.monthIndex,
    required this.isLeft,
    required this.photoIndex,
  });

  final int monthIndex;
  final bool isLeft;
  final int photoIndex;
}

class _ReorderablePhotoSlot extends StatelessWidget {
  const _ReorderablePhotoSlot({
    required this.imageUrl,
    required this.dragData,
    required this.targetIndex,
    required this.targetIsLeft,
    required this.onAccept,
    required this.onDragStateChanged,
  });

  final String imageUrl;
  final PhotoDragData dragData;
  final int targetIndex;
  final bool targetIsLeft;
  final void Function(PhotoDragData data, bool targetIsLeft, int targetIndex) onAccept;
  final ValueChanged<bool> onDragStateChanged;

  Widget _buildPhoto() => PhotoSlot(imageUrl: imageUrl);

  @override
  Widget build(BuildContext context) {
    return DragTarget<PhotoDragData>(
      onWillAcceptWithDetails: (details) {
        final data = details.data;
        return data.monthIndex == dragData.monthIndex &&
            (data.isLeft != targetIsLeft || data.photoIndex != targetIndex);
      },
      onAcceptWithDetails: (details) {
        onAccept(details.data, targetIsLeft, targetIndex);
      },
      builder: (context, candidate, rejected) {
        final highlighted = candidate.isNotEmpty;
        final displayPhoto = _buildPhoto();
        final slot = AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: highlighted ? Border.all(color: Colors.black45, width: 2) : null,
          ),
          padding: highlighted ? const EdgeInsets.all(2) : EdgeInsets.zero,
          child: Listener(
            onPointerDown: (_) => onDragStateChanged(true),
            onPointerUp: (_) => onDragStateChanged(false),
            onPointerCancel: (_) => onDragStateChanged(false),
            child: LongPressDraggable<PhotoDragData>(
              data: dragData,
              feedback: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: 120,
                  height: 140,
                  child: _buildPhoto(),
                ),
              ),
              childWhenDragging: Opacity(
                opacity: 0.2,
                child: _buildPhoto(),
              ),
              child: displayPhoto,
              onDragStarted: () => onDragStateChanged(true),
              onDragEnd: (_) => onDragStateChanged(false),
              onDraggableCanceled: (_, __) => onDragStateChanged(false),
              onDragCompleted: () => onDragStateChanged(false),
            ),
          ),
        );
        return slot;
      },
    );
  }
}

class _DragBlockerGestureRecognizer extends HorizontalDragGestureRecognizer {
  @override
  void addPointer(PointerDownEvent event) {
    super.addPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
    super.rejectGesture(pointer);
  }
}

List<AlbumMonth> _generateAlbumMonths() {
  return List<AlbumMonth>.generate(
    _monthNames.length,
    (index) {
      final left = _buildPhotoSet(index * 2, 5);
      final right = _buildPhotoSet(index * 2 + 5, 6);
      return AlbumMonth(
        name: _monthNames[index],
        order: index + 1,
        leftPhotos: left,
        rightPhotos: right,
      );
    },
  );
}

const List<List<Color>> monthGradients = [
  [Color(0xFFF5F5F5), Color(0xFFEEEEEE)],
  [Color(0xFFE0E0E0), Color(0xFFBDBDBD)],
  [Color(0xFFD7CCC8), Color(0xFFB0BEC5)],
  [Color(0xFFECEFF1), Color(0xFFCFD8DC)],
  [Color(0xFFE8EAF6), Color(0xFFC5CAE9)],
  [Color(0xFFF0F0F0), Color(0xFFD6D6D6)],
];

const List<String> _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> _foodPhotoUrls = [
  'https://images.unsplash.com/photo-1504674900247-0877df9cc836?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1466978913421-dad2ebd01d17?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1504384308090-c894fdcc538d?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1512058564366-18510be2db19?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1505250469679-203ad9ced0cb?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1473093295043-cdd812d0e601?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1490645935967-10de6ba17061?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1447078806655-40579c2520d6?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1504674900247-b8ecb1990227?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1546069901-ba9599a7e63c?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1528712306091-ed0763094c98?auto=format&fit=crop&w=800&q=80',
];

List<String> _buildPhotoSet(int startIndex, int count) {
  return List<String>.generate(
    count,
    (offset) => _foodPhotoUrls[(startIndex + offset) % _foodPhotoUrls.length],
  );
}