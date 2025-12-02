import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

enum MediaType { image, video }

class MediaItem {
  final AssetEntity asset;
  final MediaType type;
  MediaItem({required this.asset, required this.type});
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<MediaItem> mediaList = [];
  final List<MediaItem> selectedItems = [];
  bool showThisMonthOnly = false;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadAllMediaFromDevice();
  }

  /// โหลดสื่อทั้งหมดจากทุกอัลบั้ม
  Future<void> loadAllMediaFromDevice() async {
    final ps = await PhotoManager.requestPermissionExtend();
    if (!ps.isAuth) {
      PhotoManager.openSetting();
      return;
    }

    List<AssetPathEntity> albums =
        await PhotoManager.getAssetPathList(type: RequestType.all);

    List<AssetEntity> allAssets = [];

    for (var album in albums) {
      // โหลด page แรก 100 ไฟล์ก่อน (สามารถเพิ่มจำนวนได้)
      List<AssetEntity> assets = await album.getAssetListPaged(page: 0, size: 500);
      allAssets.addAll(assets);
    }

    // กรองเดือนนี้ถ้าต้องการ
    if (showThisMonthOnly) {
      final now = DateTime.now();
      allAssets = allAssets.where((a) {
        final dt = a.createDateTime;
        return dt.year == now.year && dt.month == now.month;
      }).toList();
    }

    // เรียงจากใหม่ไปเก่า
    allAssets.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));

    final List<MediaItem> temp = allAssets.map((a) {
      return MediaItem(
        asset: a,
        type: a.type == AssetType.video ? MediaType.video : MediaType.image,
      );
    }).toList();

    setState(() {
      mediaList
        ..clear()
        ..addAll(temp);
      isLoading = false;
    });
  }

  void toggleThisMonth(bool value) async {
    setState(() {
      showThisMonthOnly = value;
      isLoading = true;
    });
    await loadAllMediaFromDevice();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("MEDIA VIEW", style: TextStyle(color: Colors.white)),
        centerTitle: true,
        backgroundColor: Colors.blue,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "แสดงเฉพาะเดือนนี้",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Switch(
                  value: showThisMonthOnly,
                  onChanged: toggleThisMonth,
                  activeColor: Colors.green,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 5,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: mediaList.length,
                    itemBuilder: (context, index) {
                      final item = mediaList[index];
                      final isSelected = selectedItems.contains(item);

                      return FutureBuilder<Uint8List?>(
                        future: item.asset.thumbnailDataWithSize(
                            const ThumbnailSize(300, 300)),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return Container(color: Colors.grey.shade300);
                          }
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                if (isSelected) {
                                  selectedItems.remove(item);
                                } else {
                                  if (selectedItems.length >= 11) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(const SnackBar(
                                      content: Text(
                                        "เลือกได้สูงสุด 11 ไฟล์เท่านั้น",
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      backgroundColor: Colors.red,
                                      duration: Duration(seconds: 2),
                                    ));
                                    return;
                                  }
                                  selectedItems.add(item);
                                }
                              });
                            },
                            child: Stack(
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    border: isSelected
                                        ? Border.all(
                                            color: Colors.green, width: 3)
                                        : null,
                                  ),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.memory(snapshot.data!, fit: BoxFit.cover),
                                      if (item.type == MediaType.video)
                                        const Align(
                                          alignment: Alignment.bottomRight,
                                          child: Padding(
                                            padding: EdgeInsets.all(4),
                                            child: Icon(
                                              Icons.play_circle_fill,
                                              color: Colors.white,
                                              size: 26,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Container(
                                    color: Colors.black38,
                                    child: Center(
                                      child: Text(
                                        "${selectedItems.indexOf(item) + 1}",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 28,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text("${selectedItems.length} selected"),
            ),
            Row(
              children: [
                ElevatedButton(
                  onPressed: selectedItems.isEmpty
                      ? null
                      : () {
                          setState(() {
                            mediaList.removeWhere(
                                (m) => selectedItems.contains(m));
                            selectedItems.clear();
                          });
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  child: const Text("Delete",
                      style: TextStyle(color: Colors.white)),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: selectedItems.isEmpty
                      ? null
                      : () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      SelectedMediaPage(items: selectedItems)));
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                  child: const Text("Next",
                      style: TextStyle(color: Colors.white)),
                ),
                const SizedBox(width: 10),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SelectedMediaPage extends StatefulWidget {
  final List<MediaItem> items;
  const SelectedMediaPage({super.key, required this.items});

  @override
  State<SelectedMediaPage> createState() => _SelectedMediaPageState();
}

class _SelectedMediaPageState extends State<SelectedMediaPage> {
  final Map<AssetEntity, VideoPlayerController> controllers = {};

  @override
  void initState() {
    super.initState();
    for (var item in widget.items) {
      if (item.type == MediaType.video) {
        item.asset.file.then((file) {
          if (file == null) return;
          final controller = VideoPlayerController.file(file)
            ..initialize().then((_) => setState(() {}));
          controllers[item.asset] = controller;
        });
      }
    }
  }

  @override
  void dispose() {
    for (var c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Selected Media")),
      body: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        itemCount: widget.items.length,
        itemBuilder: (context, index) {
          final item = widget.items[index];

          if (item.type == MediaType.image) {
            return FutureBuilder(
              future: item.asset.file,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return Image.file(snapshot.data!, fit: BoxFit.cover);
              },
            );
          }

          final controller = controllers[item.asset];
          if (controller == null || !controller.value.isInitialized) {
            return const Center(child: CircularProgressIndicator());
          }

          return GestureDetector(
            onTap: () {
              controller.value.isPlaying
                  ? controller.pause()
                  : controller.play();
              setState(() {});
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
                const Icon(Icons.play_circle_fill, color: Colors.white, size: 50),
              ],
            ),
          );
        },
      ),
    );
  }
}
