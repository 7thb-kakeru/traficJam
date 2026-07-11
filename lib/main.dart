import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const RushEscapeApp());

const int boardSize = 6;

enum Direction { horizontal, vertical }

enum ExitEdge { right, bottom }

class Vehicle {
  const Vehicle({
    required this.id,
    required this.row,
    required this.col,
    required this.length,
    required this.direction,
    required this.color,
    this.isTarget = false,
    this.imageAsset,
  });

  final String id;
  final int row;
  final int col;
  final int length;
  final Direction direction;
  final Color color;
  final bool isTarget;
  final String? imageAsset;

  Iterable<Point<int>> get cells sync* {
    for (var i = 0; i < length; i++) {
      yield Point(
        row + (direction == Direction.vertical ? i : 0),
        col + (direction == Direction.horizontal ? i : 0),
      );
    }
  }

  Vehicle moveBy(int delta) => Vehicle(
    id: id,
    row: row + (direction == Direction.vertical ? delta : 0),
    col: col + (direction == Direction.horizontal ? delta : 0),
    length: length,
    direction: direction,
    color: color,
    isTarget: isTarget,
    imageAsset: imageAsset,
  );

  Vehicle copyWith({
    String? id,
    int? row,
    int? col,
    int? length,
    Direction? direction,
    Color? color,
    bool? isTarget,
    String? imageAsset,
    bool clearImageAsset = false,
  }) => Vehicle(
    id: id ?? this.id,
    row: row ?? this.row,
    col: col ?? this.col,
    length: length ?? this.length,
    direction: direction ?? this.direction,
    color: color ?? this.color,
    isTarget: isTarget ?? this.isTarget,
    imageAsset: clearImageAsset ? null : imageAsset ?? this.imageAsset,
  );

  Map<String, Object> toJson() {
    final json = <String, Object>{
      'id': id,
      'row': row,
      'col': col,
      'length': length,
      'direction': direction.name,
      'color':
          '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}',
      'target': isTarget,
    };
    final image = imageAsset?.trim();
    if (image != null && image.isNotEmpty) {
      json['image'] = image;
    }
    return json;
  }

  static Vehicle fromJson(Map<String, dynamic> json) => Vehicle(
    id: json['id'] as String,
    row: json['row'] as int,
    col: json['col'] as int,
    length: json['length'] as int,
    direction: (json['direction'] as String) == 'vertical'
        ? Direction.vertical
        : Direction.horizontal,
    color: _parseColor(json['color'] as String),
    isTarget: json['target'] == true,
    imageAsset: json['image'] as String?,
  );
}

class Stage {
  const Stage({
    required this.id,
    required this.name,
    required this.best,
    required this.vehicles,
    this.category = 'Original',
    this.exitEdge = ExitEdge.right,
    this.exitIndex = 2,
  });

  final String id;
  final String name;
  final int best;
  final List<Vehicle> vehicles;
  final String category;
  final ExitEdge exitEdge;
  final int exitIndex;

  Stage copyWith({
    String? id,
    String? name,
    int? best,
    List<Vehicle>? vehicles,
    String? category,
    ExitEdge? exitEdge,
    int? exitIndex,
  }) => Stage(
    id: id ?? this.id,
    name: name ?? this.name,
    best: best ?? this.best,
    vehicles: vehicles ?? this.vehicles,
    category: category ?? this.category,
    exitEdge: exitEdge ?? this.exitEdge,
    exitIndex: exitIndex ?? this.exitIndex,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'best': best,
    'category': category,
    'exitEdge': exitEdge.name,
    'exitIndex': exitIndex,
    'vehicles': vehicles.map((vehicle) => vehicle.toJson()).toList(),
  };

  static Stage fromJson(Map<String, dynamic> json, {String? category}) => Stage(
    id: json['id'] as String,
    name: json['name'] as String,
    best: json['best'] as int? ?? 18,
    category: json['category'] as String? ?? category ?? 'Original',
    exitEdge: (json['exitEdge'] as String? ?? 'right') == 'bottom'
        ? ExitEdge.bottom
        : ExitEdge.right,
    exitIndex: json['exitIndex'] as int? ?? 2,
    vehicles: (json['vehicles'] as List<dynamic>)
        .map((item) => Vehicle.fromJson(item as Map<String, dynamic>))
        .toList(),
  );
}

class Point<T extends num> {
  const Point(this.row, this.col);
  final T row;
  final T col;
}

class GameController extends ChangeNotifier {
  GameController(this.stage) : vehicles = List.of(stage.vehicles);

  final Stage stage;
  List<Vehicle> vehicles;
  int moves = 0;
  bool solved = false;

  Vehicle get target => vehicles.firstWhere((vehicle) => vehicle.isTarget);

  int get score {
    final penalty = math.max(0, moves - stage.best) * 35;
    final remainingBonus = math.max(0, stage.best - moves) * 15;
    return math.max(100, 1000 + remainingBonus - penalty);
  }

  void reset() {
    vehicles = List.of(stage.vehicles);
    moves = 0;
    solved = false;
    notifyListeners();
  }

  Vehicle? vehicleAt(int row, int col) {
    for (final vehicle in vehicles.reversed) {
      if (vehicle.cells.any((cell) => cell.row == row && cell.col == col)) {
        return vehicle;
      }
    }
    return null;
  }

  bool move(String id, int delta) {
    if (delta == 0 || solved) return false;
    final index = vehicles.indexWhere((vehicle) => vehicle.id == id);
    if (index < 0) return false;
    final vehicle = vehicles[index];
    final step = delta.sign;
    var current = vehicle;
    var moved = 0;
    while (moved.abs() < delta.abs()) {
      final next = current.moveBy(step);
      if (!_canOccupy(next, ignoreId: id)) break;
      current = next;
      moved += step;
    }
    if (moved == 0) return false;
    vehicles = [...vehicles]..[index] = current;
    moves += moved.abs();
    solved = _isSolved(current);
    HapticFeedback.selectionClick();
    notifyListeners();
    return true;
  }

  bool _canOccupy(Vehicle vehicle, {required String ignoreId}) {
    for (final cell in vehicle.cells) {
      if (cell.row < 0 || cell.row >= boardSize || cell.col < 0) return false;
      if (cell.col >= boardSize) return false;
      final blocker = vehicleAt(cell.row, cell.col);
      if (blocker != null && blocker.id != ignoreId) return false;
    }
    return true;
  }

  bool _isSolved(Vehicle vehicle) =>
      vehicle.isTarget &&
      switch (stage.exitEdge) {
        ExitEdge.right =>
          vehicle.direction == Direction.horizontal &&
              vehicle.row == stage.exitIndex &&
              vehicle.col + vehicle.length - 1 == boardSize - 1,
        ExitEdge.bottom =>
          vehicle.direction == Direction.vertical &&
              vehicle.col == stage.exitIndex &&
              vehicle.row + vehicle.length - 1 == boardSize - 1,
      };
}

class RushEscapeApp extends StatelessWidget {
  const RushEscapeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Rush Escape',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff2563eb),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xff111827),
        textTheme: ThemeData.dark().textTheme.apply(
          fontFamily: 'Arial',
          bodyColor: Colors.white,
          displayColor: Colors.white,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Stage>> _stagesFuture;
  final Map<String, Stage> _savedStages = {};

  @override
  void initState() {
    super.initState();
    _stagesFuture = _loadStages();
  }

  Future<List<Stage>> _loadStages() async {
    final manifestRaw = await rootBundle.loadString(
      'assets/stages/manifest.json',
    );
    final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
    final stageFiles = (manifest['files'] as List<dynamic>).cast<String>();
    final stages = <Stage>[];
    for (final file in stageFiles) {
      final raw = await rootBundle.loadString(file);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final category = decoded['category'] as String?;
      stages.addAll(
        (decoded['stages'] as List<dynamic>).map(
          (item) =>
              Stage.fromJson(item as Map<String, dynamic>, category: category),
        ),
      );
    }
    return stages;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Stage>>(
      future: _stagesFuture,
      builder: (context, snapshot) {
        final stages = snapshot.data ?? const <Stage>[];
        final playableStages = _mergeStages(stages);
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            body: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xff111827), Color(0xff0f766e)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                      child: Row(
                        children: [
                          const Icon(Icons.local_shipping_rounded, size: 34),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Rush Escape',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  '6x6 board puzzle',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .72),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const TabBar(
                      tabs: [
                        Tab(icon: Icon(Icons.sports_esports), text: 'Play'),
                        Tab(icon: Icon(Icons.tune), text: 'Stage Builder'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          StageSelectScreen(
                            stages: playableStages,
                            onStageSaved: _saveStage,
                          ),
                          StageBuilderScreen(onStageReady: _saveStage),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Stage> _mergeStages(List<Stage> assetStages) {
    final merged = <String, Stage>{
      for (final stage in assetStages) stage.id: stage,
      ..._savedStages,
    }.values.toList();
    merged.sort((a, b) {
      final category = _categoryRank(
        a.category,
      ).compareTo(_categoryRank(b.category));
      if (category != 0) return category;
      return a.name.compareTo(b.name);
    });
    return merged;
  }

  void _saveStage(Stage stage) {
    setState(() => _savedStages[stage.id] = stage);
  }
}

class StageSelectScreen extends StatelessWidget {
  const StageSelectScreen({
    super.key,
    required this.stages,
    required this.onStageSaved,
  });

  final List<Stage> stages;
  final ValueChanged<Stage> onStageSaved;

  @override
  Widget build(BuildContext context) {
    if (stages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final grouped = <String, List<Stage>>{};
    for (final stage in stages) {
      grouped.putIfAbsent(stage.category, () => []).add(stage);
    }
    final categories = grouped.entries.toList()
      ..sort((a, b) => _categoryRank(a.key).compareTo(_categoryRank(b.key)));
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: categories.length,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 360,
        mainAxisExtent: 190,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemBuilder: (context, index) {
        final entry = categories[index];
        final categoryStages = entry.value;
        final preview = categoryStages.first;
        return Material(
          color: Colors.white.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CategoryStagesScreen(
                  category: entry.key,
                  stages: categoryStages,
                  onStageSaved: onStageSaved,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      MiniBoard(stage: preview),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const Icon(Icons.folder_open_rounded),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    '${categoryStages.length} stages',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .72),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${categoryStages.first.name} - ${categoryStages.last.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .56),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class CategoryStagesScreen extends StatelessWidget {
  const CategoryStagesScreen({
    super.key,
    required this.category,
    required this.stages,
    required this.onStageSaved,
  });

  final String category;
  final List<Stage> stages;
  final ValueChanged<Stage> onStageSaved;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(category)),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff111827), Color(0xff0f766e)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: GridView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: stages.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 340,
            mainAxisExtent: 132,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemBuilder: (context, index) {
            final stage = stages[index];
            return Material(
              color: Colors.white.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        GameScreen(stage: stage, onStageSaved: onStageSaved),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      MiniBoard(stage: stage),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              stage.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Best: ${stage.best} moves',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .68),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

int _categoryRank(String category) => switch (category) {
  'Original' => 0,
  'Parking Puzzle / Beginner' => 1,
  'Parking Puzzle / Intermediate' => 2,
  'Parking Puzzle / Advanced' => 3,
  _ => 99,
};

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.stage, this.onStageSaved});

  final Stage stage;
  final ValueChanged<Stage>? onStageSaved;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late Stage stage;
  late GameController controller;

  @override
  void initState() {
    super.initState();
    stage = widget.stage;
    controller = GameController(stage)..addListener(_onGameChanged);
  }

  @override
  void dispose() {
    controller
      ..removeListener(_onGameChanged)
      ..dispose();
    super.dispose();
  }

  void _onGameChanged() {
    setState(() {});
    if (controller.solved) {
      Future<void>.delayed(const Duration(milliseconds: 180), () {
        if (!mounted) return;
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('脱出成功'),
            content: Text(
              'Moves: ${controller.moves}\nScore: ${controller.score}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  controller.reset();
                },
                icon: const Icon(Icons.replay),
                label: const Text('Retry'),
              ),
            ],
          ),
        );
      });
    }
  }

  void _replaceStage(Stage nextStage) {
    controller
      ..removeListener(_onGameChanged)
      ..dispose();
    stage = nextStage;
    controller = GameController(stage)..addListener(_onGameChanged);
    widget.onStageSaved?.call(nextStage);
    setState(() {});
  }

  Future<void> _openEditor() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Edit ${stage.name}')),
          body: StageBuilderScreen(
            initialStage: stage,
            onStageReady: _replaceStage,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(stage.name),
        actions: [
          IconButton(
            tooltip: 'Edit Stage',
            onPressed: _openEditor,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Reset',
            onPressed: controller.reset,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff082f49), Color(0xff111827)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 720;
              final boardSide = math.min(
                constraints.maxWidth - 32,
                narrow
                    ? constraints.maxHeight * .62
                    : constraints.maxHeight - 56,
              );
              final board = SizedBox(
                width: boardSide,
                height: boardSide,
                child: RushBoard(controller: controller, stage: stage),
              );
              final stats = _StatsPanel(controller: controller);
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: narrow
                      ? Column(
                          children: [board, const SizedBox(height: 16), stats],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [board, const SizedBox(width: 24), stats],
                        ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class RushBoard extends StatefulWidget {
  const RushBoard({
    super.key,
    required this.controller,
    required this.stage,
    this.editor,
  });

  final GameController controller;
  final Stage stage;
  final StageBuilderController? editor;

  @override
  State<RushBoard> createState() => _RushBoardState();
}

class _RushBoardState extends State<RushBoard> {
  String? draggingId;
  Offset? dragStart;
  double dragRemainder = 0;
  bool movedDuringDrag = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = constraints.maxWidth / boardSize;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              size: Size.square(constraints.maxWidth),
              painter: BoardPainter(stage: widget.stage),
            ),
            if (widget.stage.exitEdge == ExitEdge.right)
              Positioned(
                top: cell * widget.stage.exitIndex + cell * .24,
                right: -cell * .45,
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.amberAccent.withValues(alpha: .88),
                  size: cell * .55,
                ),
              )
            else
              Positioned(
                left: cell * widget.stage.exitIndex + cell * .24,
                bottom: -cell * .45,
                child: Icon(
                  Icons.arrow_downward_rounded,
                  color: Colors.amberAccent.withValues(alpha: .88),
                  size: cell * .55,
                ),
              ),
            if (widget.editor != null)
              Positioned.fill(
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: boardSize * boardSize,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: boardSize,
                  ),
                  itemBuilder: (context, index) {
                    final row = index ~/ boardSize;
                    final col = index % boardSize;
                    return DragTarget<Object>(
                      onAcceptWithDetails: (details) {
                        final data = details.data;
                        if (data is VehicleTemplate) {
                          widget.editor!.placeTemplate(data, row, col);
                        } else if (data is String) {
                          widget.editor!.moveVehicleTo(data, row, col);
                        }
                      },
                      builder: (context, candidateData, rejectedData) {
                        return GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () => widget.editor!.placeOrSelect(row, col),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: candidateData.isEmpty
                                  ? Colors.transparent
                                  : Colors.white.withValues(alpha: .12),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            for (final vehicle in widget.controller.vehicles)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                left: vehicle.col * cell + 4,
                top: vehicle.row * cell + 4,
                width:
                    (vehicle.direction == Direction.horizontal
                            ? vehicle.length
                            : 1) *
                        cell -
                    8,
                height:
                    (vehicle.direction == Direction.vertical
                            ? vehicle.length
                            : 1) *
                        cell -
                    8,
                child: _buildVehicleControl(vehicle, cell),
              ),
          ],
        );
      },
    );
  }

  Widget _buildVehicleControl(Vehicle vehicle, double cell) {
    final vehicleWidget = VehicleWidget(
      vehicle: vehicle,
      selected: widget.editor?.selectedId == vehicle.id,
    );
    if (widget.editor != null) {
      return Draggable<String>(
        data: vehicle.id,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width:
                (vehicle.direction == Direction.horizontal
                        ? vehicle.length
                        : 1) *
                    cell -
                8,
            height:
                (vehicle.direction == Direction.vertical ? vehicle.length : 1) *
                    cell -
                8,
            child: vehicleWidget,
          ),
        ),
        childWhenDragging: Opacity(opacity: .28, child: vehicleWidget),
        child: GestureDetector(
          onTap: () => widget.editor!.selectVehicle(vehicle.id),
          child: vehicleWidget,
        ),
      );
    }
    return GestureDetector(
      onPanStart: (details) {
        draggingId = vehicle.id;
        dragStart = details.globalPosition;
        dragRemainder = 0;
        movedDuringDrag = false;
      },
      onPanUpdate: (details) {
        if (draggingId != vehicle.id) return;
        final movement = vehicle.direction == Direction.horizontal
            ? details.delta.dx
            : details.delta.dy;
        dragRemainder += movement;
        final threshold = cell * .52;
        while (dragRemainder.abs() >= threshold) {
          final moved = widget.controller.move(
            vehicle.id,
            dragRemainder.sign.toInt(),
          );
          movedDuringDrag = movedDuringDrag || moved;
          dragRemainder -= threshold * dragRemainder.sign;
          if (!moved) break;
        }
      },
      onPanEnd: (details) {
        final start = dragStart;
        if (start == null || draggingId == null) return;
        final velocity = details.velocity.pixelsPerSecond;
        final mainVelocity = vehicle.direction == Direction.horizontal
            ? velocity.dx
            : velocity.dy;
        final delta = mainVelocity.sign.toInt();
        if (!movedDuringDrag && delta != 0) {
          widget.controller.move(vehicle.id, delta);
        }
        draggingId = null;
        dragStart = null;
        dragRemainder = 0;
        movedDuringDrag = false;
      },
      child: vehicleWidget,
    );
  }
}

class VehicleWidget extends StatelessWidget {
  const VehicleWidget({
    super.key,
    required this.vehicle,
    this.selected = false,
  });

  final Vehicle vehicle;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(8);
    final imageAsset = vehicle.imageAsset?.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: vehicle.color.withValues(alpha: .42),
            blurRadius: selected ? 18 : 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color.lerp(vehicle.color, Colors.white, .22)!,
                Color.lerp(vehicle.color, Colors.black, .18)!,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: selected
                  ? Colors.white
                  : Colors.white.withValues(alpha: .28),
              width: selected ? 3 : 1.4,
            ),
          ),
          child: Stack(
            children: [
              if (imageAsset != null && imageAsset.isNotEmpty)
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox.shrink(),
                    ),
                  ),
                ),
              Align(
                alignment: vehicle.direction == Direction.horizontal
                    ? Alignment.centerLeft
                    : Alignment.topCenter,
                child: Icon(
                  vehicle.direction == Direction.horizontal
                      ? Icons.keyboard_arrow_left
                      : Icons.keyboard_arrow_up,
                  color: Colors.white.withValues(alpha: .42),
                ),
              ),
              Align(
                alignment: vehicle.direction == Direction.horizontal
                    ? Alignment.centerRight
                    : Alignment.bottomCenter,
                child: Icon(
                  vehicle.direction == Direction.horizontal
                      ? Icons.keyboard_arrow_right
                      : Icons.keyboard_arrow_down,
                  color: Colors.white.withValues(alpha: .42),
                ),
              ),
              if (imageAsset == null || imageAsset.isEmpty)
                Center(
                  child: Icon(
                    vehicle.isTarget
                        ? Icons.directions_car_filled_rounded
                        : Icons.airport_shuttle_rounded,
                    color: Colors.white,
                    size: vehicle.isTarget ? 30 : 25,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class BoardPainter extends CustomPainter {
  const BoardPainter({this.stage});

  final Stage? stage;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / boardSize;
    final background = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xff1f2937), Color(0xff374151)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      background,
    );
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .10)
      ..strokeWidth = 1;
    for (var i = 1; i < boardSize; i++) {
      canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, size.height), grid);
      canvas.drawLine(Offset(0, i * cell), Offset(size.width, i * cell), grid);
    }
    final exit = Paint()..color = Colors.amberAccent.withValues(alpha: .50);
    final stage = this.stage;
    if (stage == null || stage.exitEdge == ExitEdge.right) {
      canvas.drawRect(
        Rect.fromLTWH(size.width - 8, cell * (stage?.exitIndex ?? 2), 8, cell),
        exit,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(cell * stage.exitIndex, size.height - 8, cell, 8),
        exit,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BoardPainter oldDelegate) =>
      oldDelegate.stage?.exitEdge != stage?.exitEdge ||
      oldDelegate.stage?.exitIndex != stage?.exitIndex;
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: .14)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Score',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              _Metric(label: 'Moves', value: '${controller.moves}'),
              _Metric(label: 'Par', value: '${controller.stage.best}'),
              _Metric(label: 'Score', value: '${controller.score}'),
              const SizedBox(height: 18),
              Text(
                'Target car exits from row 3. Drag vehicles only along their own direction.',
                style: TextStyle(color: Colors.white.withValues(alpha: .68)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.white.withValues(alpha: .72)),
          ),
          const Spacer(),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class VehicleTemplate {
  const VehicleTemplate({
    required this.direction,
    required this.length,
    required this.color,
    this.imageAsset,
  });

  final Direction direction;
  final int length;
  final Color color;
  final String? imageAsset;
}

class _StageTsvCodec {
  static Stage parse(
    String raw, {
    required String fallbackId,
    required String fallbackName,
    required String fallbackCategory,
    required int fallbackBest,
    required ExitEdge fallbackExitEdge,
    required int fallbackExitIndex,
  }) {
    final rows = raw
        .split(RegExp(r'\r?\n'))
        .map((line) => line.split('\t').map((cell) => cell.trim()).toList())
        .where((cells) => cells.any((cell) => cell.isNotEmpty))
        .toList();
    if (rows.isEmpty) {
      throw const FormatException('TSV is empty.');
    }

    var name = fallbackName;
    var category = fallbackCategory;
    var best = fallbackBest;
    var exitEdge = fallbackExitEdge;
    var exitIndex = fallbackExitIndex;
    final vehicleRows = <List<String>>[];

    for (final row in rows) {
      final key = row.first.toLowerCase();
      final value = row.length > 1 ? row[1] : '';
      switch (key) {
        case 'name':
        case 'stage':
        case 'stagename':
        case 'stage_name':
          if (value.isNotEmpty) name = value;
        case 'category':
        case 'folder':
          if (value.isNotEmpty) category = value;
        case 'best':
        case 'bestmoves':
        case 'best_moves':
          best = int.tryParse(value) ?? best;
        case 'exitedge':
        case 'exit_edge':
        case 'exit':
          exitEdge = _parseExitEdge(value, fallback: exitEdge);
        case 'exitindex':
        case 'exit_index':
        case 'exitline':
        case 'exit_line':
          final parsed = int.tryParse(value);
          if (parsed != null) exitIndex = _normalizeIndex(parsed);
        default:
          vehicleRows.add(row);
      }
    }

    final vehicles = _looksLikeGrid(vehicleRows)
        ? _parseGrid(vehicleRows)
        : _parseVehicleRows(vehicleRows);
    if (vehicles.isEmpty) {
      throw const FormatException('No vehicles found in TSV.');
    }
    return Stage(
      id: fallbackId,
      name: name,
      best: best,
      category: category,
      exitEdge: exitEdge,
      exitIndex: exitIndex,
      vehicles: vehicles,
    );
  }

  static bool _looksLikeGrid(List<List<String>> rows) {
    if (rows.length != boardSize) return false;
    if (rows.any((row) => row.length != boardSize)) return false;
    final first = rows.first.map((cell) => cell.toLowerCase()).toSet();
    return !first.contains('row') &&
        !first.contains('col') &&
        !first.contains('direction') &&
        !first.contains('length');
  }

  static List<Vehicle> _parseGrid(List<List<String>> rows) {
    final positions = <String, List<Point<int>>>{};
    for (var row = 0; row < boardSize; row++) {
      for (var col = 0; col < boardSize; col++) {
        final id = rows[row][col].trim();
        if (id.isEmpty || id == '.' || id == '-') continue;
        positions.putIfAbsent(id, () => []).add(Point(row, col));
      }
    }
    final colors = _vehicleColors();
    final vehicles = <Vehicle>[];
    for (final entry in positions.entries) {
      final cells = entry.value;
      final sameRow = cells.every((cell) => cell.row == cells.first.row);
      final sameCol = cells.every((cell) => cell.col == cells.first.col);
      if (!sameRow && !sameCol) {
        throw FormatException('Vehicle ${entry.key} is not a straight line.');
      }
      final rows = cells.map((cell) => cell.row).toList()..sort();
      final cols = cells.map((cell) => cell.col).toList()..sort();
      final direction = sameRow ? Direction.horizontal : Direction.vertical;
      final length = cells.length;
      if (length < 2 || length > 3) {
        throw FormatException('Vehicle ${entry.key} must be length 2 or 3.');
      }
      vehicles.add(
        Vehicle(
          id: entry.key,
          row: rows.first,
          col: cols.first,
          length: length,
          direction: direction,
          color: entry.key == 'A'
              ? const Color(0xffef4444)
              : colors[vehicles.length % colors.length],
          isTarget: entry.key == 'A',
        ),
      );
    }
    vehicles.sort((a, b) => a.id.compareTo(b.id));
    if (vehicles.every((vehicle) => !vehicle.isTarget) && vehicles.isNotEmpty) {
      vehicles[0] = vehicles[0].copyWith(isTarget: true);
    }
    return vehicles;
  }

  static List<Vehicle> _parseVehicleRows(List<List<String>> rows) {
    if (rows.isEmpty) return const [];
    final header = rows.first.map((cell) => cell.toLowerCase()).toList();
    final hasHeader =
        header.contains('id') &&
        (header.contains('row') || header.contains('r')) &&
        (header.contains('col') ||
            header.contains('column') ||
            header.contains('c'));
    final dataRows = hasHeader ? rows.skip(1) : rows;
    final colors = _vehicleColors();
    final vehicles = <Vehicle>[];
    for (final row in dataRows) {
      if (row.every((cell) => cell.isEmpty)) continue;
      final id = _field(row, header, hasHeader, 'id', 0);
      if (id.isEmpty) continue;
      final rowValue = _parseIndex(
        _fieldAny(row, header, hasHeader, ['row', 'r'], 1),
      );
      final colValue = _parseIndex(
        _fieldAny(row, header, hasHeader, ['col', 'column', 'c'], 2),
      );
      final length =
          int.tryParse(
            _fieldAny(row, header, hasHeader, ['length', 'len', 'size'], 3),
          ) ??
          2;
      final direction = _parseDirection(
        _fieldAny(row, header, hasHeader, ['direction', 'dir'], 4),
      );
      final colorText = _field(row, header, hasHeader, 'color', 5);
      final targetText = _fieldAny(row, header, hasHeader, [
        'target',
        'isTarget',
      ], 6);
      final image = _fieldAny(row, header, hasHeader, [
        'image',
        'imageAsset',
      ], 7);
      vehicles.add(
        Vehicle(
          id: id,
          row: rowValue,
          col: colValue,
          length: length,
          direction: direction,
          color: colorText.isEmpty
              ? (id == 'A'
                    ? const Color(0xffef4444)
                    : colors[vehicles.length % colors.length])
              : _parseColor(colorText),
          isTarget: _parseBool(targetText) || id == 'A',
          imageAsset: image.isEmpty ? null : image,
        ),
      );
    }
    if (vehicles.every((vehicle) => !vehicle.isTarget) && vehicles.isNotEmpty) {
      vehicles[0] = vehicles[0].copyWith(isTarget: true);
    }
    return vehicles;
  }

  static String _field(
    List<String> row,
    List<String> header,
    bool hasHeader,
    String name,
    int fallbackIndex,
  ) {
    if (hasHeader) {
      final index = header.indexOf(name.toLowerCase());
      if (index >= 0 && index < row.length) return row[index];
      return '';
    }
    return fallbackIndex < row.length ? row[fallbackIndex] : '';
  }

  static String _fieldAny(
    List<String> row,
    List<String> header,
    bool hasHeader,
    List<String> names,
    int fallbackIndex,
  ) {
    for (final name in names) {
      final value = _field(row, header, hasHeader, name, fallbackIndex);
      if (value.isNotEmpty) return value;
    }
    return fallbackIndex < row.length ? row[fallbackIndex] : '';
  }

  static int _parseIndex(String value) {
    final parsed = int.tryParse(value) ?? 0;
    return _normalizeIndex(parsed);
  }

  static int _normalizeIndex(int value) {
    final zeroBased = value >= 1 && value <= boardSize ? value - 1 : value;
    return zeroBased.clamp(0, boardSize - 1).toInt();
  }

  static Direction _parseDirection(String value) {
    final normalized = value.toLowerCase();
    if (normalized == 'v' || normalized == 'vertical' || normalized == '縦') {
      return Direction.vertical;
    }
    return Direction.horizontal;
  }

  static ExitEdge _parseExitEdge(String value, {required ExitEdge fallback}) {
    final normalized = value.toLowerCase();
    if (normalized == 'bottom' || normalized == 'down' || normalized == '下') {
      return ExitEdge.bottom;
    }
    if (normalized == 'right' || normalized == '右') return ExitEdge.right;
    return fallback;
  }

  static bool _parseBool(String value) {
    final normalized = value.toLowerCase();
    return normalized == 'true' ||
        normalized == '1' ||
        normalized == 'yes' ||
        normalized == 'y';
  }

  static List<Color> _vehicleColors() => const [
    Color(0xff3b82f6),
    Color(0xff22c55e),
    Color(0xffeab308),
    Color(0xffa855f7),
    Color(0xfff97316),
    Color(0xff14b8a6),
    Color(0xff64748b),
  ];
}

class StageBuilderController extends ChangeNotifier {
  StageBuilderController({Stage? initialStage}) {
    stageId =
        initialStage?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}';
    stageName = initialStage?.name ?? 'Custom Stage';
    category = initialStage?.category ?? 'Custom Stages';
    best = initialStage?.best ?? 18;
    exitEdge = initialStage?.exitEdge ?? ExitEdge.bottom;
    exitIndex = initialStage?.exitIndex ?? 2;
    if (initialStage == null) {
      vehicles = [
        const Vehicle(
          id: 'A',
          row: 0,
          col: 2,
          length: 2,
          direction: Direction.vertical,
          color: Color(0xffef4444),
          isTarget: true,
        ),
      ];
    }
    if (initialStage != null) {
      vehicles = initialStage.vehicles
          .map((vehicle) => vehicle.copyWith())
          .toList();
      selectedId = vehicles.isEmpty ? null : vehicles.first.id;
      final selected = selectedVehicle;
      if (selected != null) {
        direction = selected.direction;
        length = selected.length;
        color = selected.color;
      }
    }
    _refreshGame();
  }

  late String stageId;
  late String stageName;
  late String category;
  late int best;
  late ExitEdge exitEdge;
  late int exitIndex;
  List<Vehicle> vehicles = [
    const Vehicle(
      id: 'A',
      row: 2,
      col: 0,
      length: 2,
      direction: Direction.horizontal,
      color: Color(0xffef4444),
      isTarget: true,
    ),
  ];
  String? selectedId = 'A';
  Direction direction = Direction.horizontal;
  int length = 2;
  Color color = const Color(0xff22c55e);
  late GameController preview;

  Vehicle? get selectedVehicle {
    final id = selectedId;
    if (id == null) return null;
    for (final vehicle in vehicles) {
      if (vehicle.id == id) return vehicle;
    }
    return null;
  }

  List<VehicleTemplate> get templates => [
    VehicleTemplate(
      direction: Direction.horizontal,
      length: 2,
      color: color,
      imageAsset: selectedVehicle?.imageAsset,
    ),
    VehicleTemplate(
      direction: Direction.horizontal,
      length: 3,
      color: color,
      imageAsset: selectedVehicle?.imageAsset,
    ),
    VehicleTemplate(
      direction: Direction.vertical,
      length: 2,
      color: color,
      imageAsset: selectedVehicle?.imageAsset,
    ),
    VehicleTemplate(
      direction: Direction.vertical,
      length: 3,
      color: color,
      imageAsset: selectedVehicle?.imageAsset,
    ),
  ];

  void _refreshGame() {
    preview = GameController(stage);
  }

  Stage get stage => Stage(
    id: stageId,
    name: stageName.trim().isEmpty ? 'Custom Stage' : stageName.trim(),
    best: math.max(1, best),
    category: category,
    exitEdge: exitEdge,
    exitIndex: exitIndex,
    vehicles: List.of(vehicles),
  );

  void selectVehicle(String id) {
    selectedId = id;
    final vehicle = vehicles.firstWhere((item) => item.id == id);
    direction = vehicle.direction;
    length = vehicle.length;
    color = vehicle.color;
    notifyListeners();
  }

  void placeOrSelect(int row, int col) {
    final existing = preview.vehicleAt(row, col);
    if (existing != null) {
      selectVehicle(existing.id);
    }
  }

  void placeTemplate(VehicleTemplate template, int row, int col) {
    final id = _nextId();
    final vehicle = Vehicle(
      id: id,
      row: row,
      col: col,
      length: template.length,
      direction: template.direction,
      color: template.color,
      imageAsset: template.imageAsset,
    );
    if (!_fits(vehicle) || _overlaps(vehicle)) return;
    vehicles = [...vehicles, vehicle];
    selectedId = id;
    direction = template.direction;
    length = template.length;
    color = template.color;
    _refreshGame();
    notifyListeners();
  }

  void moveVehicleTo(String id, int row, int col) {
    final index = vehicles.indexWhere((vehicle) => vehicle.id == id);
    if (index < 0) return;
    final updated = vehicles[index].copyWith(row: row, col: col);
    if (!_fits(updated) || _overlaps(updated, ignoreId: id)) return;
    vehicles = [...vehicles]..[index] = updated;
    selectedId = id;
    _refreshGame();
    notifyListeners();
  }

  void selectPaletteColor(Color color) {
    this.color = color;
    notifyListeners();
  }

  void updateStageName(String value) {
    stageName = value;
    notifyListeners();
  }

  void updateCategory(String value) {
    category = value;
    notifyListeners();
  }

  void updateBest(int value) {
    best = math.max(1, value);
    notifyListeners();
  }

  void updateExit({ExitEdge? edge, int? index}) {
    exitEdge = edge ?? exitEdge;
    exitIndex = (index ?? exitIndex).clamp(0, boardSize - 1).toInt();
    final targetIndex = vehicles.indexWhere((vehicle) => vehicle.isTarget);
    if (targetIndex >= 0) {
      final target = vehicles[targetIndex];
      final updated = switch (exitEdge) {
        ExitEdge.right => target.copyWith(
          row: exitIndex,
          col: math.min(target.col, boardSize - target.length),
          direction: Direction.horizontal,
        ),
        ExitEdge.bottom => target.copyWith(
          row: math.min(target.row, boardSize - target.length),
          col: exitIndex,
          direction: Direction.vertical,
        ),
      };
      if (_fits(updated) && !_overlaps(updated, ignoreId: target.id)) {
        vehicles = [...vehicles]..[targetIndex] = updated;
        selectedId = target.id;
      }
    }
    _refreshGame();
    notifyListeners();
  }

  void updateSelected({Direction? direction, int? length, Color? color}) {
    final id = selectedId;
    if (id == null) return;
    final index = vehicles.indexWhere((vehicle) => vehicle.id == id);
    if (index < 0) return;
    final updated = vehicles[index].copyWith(
      direction: direction,
      length: length,
      color: color,
    );
    if (!_fits(updated) || _overlaps(updated, ignoreId: id)) return;
    vehicles = [...vehicles]..[index] = updated;
    this.direction = updated.direction;
    this.length = updated.length;
    this.color = updated.color;
    _refreshGame();
    notifyListeners();
  }

  void updateSelectedImage(String value) {
    final id = selectedId;
    if (id == null) return;
    final index = vehicles.indexWhere((vehicle) => vehicle.id == id);
    if (index < 0) return;
    final trimmed = value.trim();
    vehicles = [...vehicles]
      ..[index] = vehicles[index].copyWith(
        imageAsset: trimmed.isEmpty ? null : trimmed,
        clearImageAsset: trimmed.isEmpty,
      );
    _refreshGame();
    notifyListeners();
  }

  void importTsv(String raw) {
    final imported = _StageTsvCodec.parse(
      raw,
      fallbackId: stageId,
      fallbackName: stageName,
      fallbackCategory: category,
      fallbackBest: best,
      fallbackExitEdge: exitEdge,
      fallbackExitIndex: exitIndex,
    );
    stageName = imported.name;
    category = imported.category;
    best = imported.best;
    exitEdge = imported.exitEdge;
    exitIndex = imported.exitIndex;
    vehicles = imported.vehicles;
    selectedId = vehicles.isEmpty ? null : vehicles.first.id;
    final selected = selectedVehicle;
    if (selected != null) {
      direction = selected.direction;
      length = selected.length;
      color = selected.color;
    }
    _refreshGame();
    notifyListeners();
  }

  void removeSelected() {
    final id = selectedId;
    if (id == null) return;
    removeVehicle(id);
  }

  void removeVehicle(String id) {
    final targetCount = vehicles.where((vehicle) => vehicle.isTarget).length;
    final deletingTarget = vehicles.any(
      (vehicle) => vehicle.id == id && vehicle.isTarget,
    );
    if (deletingTarget && targetCount <= 1) return;
    vehicles = vehicles.where((vehicle) => vehicle.id != id).toList();
    selectedId = vehicles.isEmpty ? null : vehicles.first.id;
    _refreshGame();
    notifyListeners();
  }

  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'stages': [stage.toJson()],
  });

  String _nextId() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    for (final letter in alphabet.split('')) {
      if (vehicles.every((vehicle) => vehicle.id != letter)) return letter;
    }
    return 'V${vehicles.length + 1}';
  }

  bool _fits(Vehicle vehicle) => vehicle.cells.every(
    (cell) =>
        cell.row >= 0 &&
        cell.row < boardSize &&
        cell.col >= 0 &&
        cell.col < boardSize,
  );

  bool _overlaps(Vehicle vehicle, {String? ignoreId}) {
    final occupied = <String>{};
    for (final other in vehicles) {
      if (other.id == ignoreId) continue;
      for (final cell in other.cells) {
        occupied.add('${cell.row}:${cell.col}');
      }
    }
    return vehicle.cells.any(
      (cell) => occupied.contains('${cell.row}:${cell.col}'),
    );
  }
}

class StageBuilderScreen extends StatefulWidget {
  const StageBuilderScreen({
    super.key,
    required this.onStageReady,
    this.initialStage,
  });

  final ValueChanged<Stage> onStageReady;
  final Stage? initialStage;

  @override
  State<StageBuilderScreen> createState() => _StageBuilderScreenState();
}

class _StageBuilderScreenState extends State<StageBuilderScreen> {
  late final StageBuilderController editor;

  @override
  void initState() {
    super.initState();
    editor = StageBuilderController(initialStage: widget.initialStage)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 720;
        final boardSide = narrow
            ? math.min(constraints.maxWidth - 32, 390.0)
            : math.min(
                math.min(
                  constraints.maxHeight - 40,
                  constraints.maxWidth * .46,
                ),
                400.0,
              );
        final board = SizedBox(
          width: boardSide,
          height: boardSide,
          child: RushBoard(
            controller: editor.preview,
            stage: editor.stage,
            editor: editor,
          ),
        );
        final panel = _BuilderPanel(
          editor: editor,
          onPlay: () {
            final stage = editor.stage;
            widget.onStageReady(stage);
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    GameScreen(stage: stage, onStageSaved: widget.onStageReady),
              ),
            );
          },
        );
        if (narrow) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [board, const SizedBox(height: 14), panel]),
          );
        }
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                board,
                const SizedBox(width: 22),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.max(320, constraints.maxHeight - 40),
                    ),
                    child: SingleChildScrollView(child: panel),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BuilderPanel extends StatelessWidget {
  const _BuilderPanel({required this.editor, required this.onPlay});

  final StageBuilderController editor;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    const swatches = [
      Color(0xff22c55e),
      Color(0xff3b82f6),
      Color(0xffeab308),
      Color(0xffa855f7),
      Color(0xfff97316),
      Color(0xff14b8a6),
    ];
    const categories = [
      'Custom Stages',
      'Original',
      'Parking Puzzle / Beginner',
      'Parking Puzzle / Intermediate',
      'Parking Puzzle / Advanced',
    ];
    final selected = editor.selectedVehicle;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 430),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white.withValues(alpha: .14)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Stage Builder',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: ValueKey('name-${editor.stageId}'),
                initialValue: editor.stageName,
                decoration: const InputDecoration(
                  labelText: 'Stage name',
                  prefixIcon: Icon(Icons.drive_file_rename_outline),
                  border: OutlineInputBorder(),
                ),
                onChanged: editor.updateStageName,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: categories.contains(editor.category)
                          ? editor.category
                          : 'Custom Stages',
                      decoration: const InputDecoration(
                        labelText: 'Save folder',
                        prefixIcon: Icon(Icons.folder_outlined),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        for (final category in categories)
                          DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) editor.updateCategory(value);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      key: ValueKey('best-${editor.stageId}'),
                      initialValue: '${editor.best}',
                      decoration: const InputDecoration(
                        labelText: 'Best',
                        prefixIcon: Icon(Icons.flag_outlined),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (value) {
                        final parsed = int.tryParse(value);
                        if (parsed != null) editor.updateBest(parsed);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<ExitEdge>(
                      segments: const [
                        ButtonSegment(
                          value: ExitEdge.right,
                          icon: Icon(Icons.arrow_forward_rounded),
                        ),
                        ButtonSegment(
                          value: ExitEdge.bottom,
                          icon: Icon(Icons.arrow_downward_rounded),
                        ),
                      ],
                      selected: {editor.exitEdge},
                      onSelectionChanged: (value) =>
                          editor.updateExit(edge: value.first),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 154,
                    child: DropdownButtonFormField<int>(
                      initialValue: editor.exitIndex,
                      decoration: const InputDecoration(
                        labelText: 'Exit line',
                        prefixIcon: Icon(Icons.output_rounded),
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                      items: [
                        for (var index = 0; index < boardSize; index++)
                          DropdownMenuItem(
                            value: index,
                            child: Text('${index + 1}'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) editor.updateExit(index: value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const _PanelLabel(icon: Icons.palette_outlined, label: 'Color'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final swatch in swatches)
                    Tooltip(
                      message: 'Color',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => editor.selectPaletteColor(swatch),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: swatch,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: editor.color == swatch
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: .24),
                              width: editor.color == swatch ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const _PanelLabel(
                icon: Icons.add_road_outlined,
                label: 'Drag vehicle',
              ),
              const SizedBox(height: 6),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.34,
                children: [
                  for (final template in editor.templates)
                    _PaletteVehicleCard(template: template, compact: true),
                ],
              ),
              const SizedBox(height: 10),
              _TrashDropTarget(
                selectedVehicle: selected,
                onAccept: editor.removeVehicle,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onPlay,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Save & Play'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Remove Selected',
                    onPressed: editor.removeSelected,
                    icon: const Icon(Icons.delete_outline),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Export JSON',
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Stage JSON'),
                        content: SingleChildScrollView(
                          child: SelectableText(editor.exportJson()),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: editor.exportJson()),
                              );
                              Navigator.pop(context);
                            },
                            child: const Text('Copy'),
                          ),
                        ],
                      ),
                    ),
                    icon: const Icon(Icons.data_object),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Vehicle Image',
                    onPressed: selected == null
                        ? null
                        : () => _showVehicleImageDialog(context, selected),
                    icon: const Icon(Icons.image_outlined),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Import TSV',
                    onPressed: () => _showTsvImportDialog(context),
                    icon: const Icon(Icons.table_rows_outlined),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showVehicleImageDialog(BuildContext context, Vehicle selected) {
    final controller = TextEditingController(text: selected.imageAsset ?? '');
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Vehicle ${selected.id} image'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Image asset path',
            hintText: 'assets/vehicles/car_red.png',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              editor.updateSelectedImage('');
              Navigator.pop(dialogContext);
            },
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              editor.updateSelectedImage(controller.text);
              Navigator.pop(dialogContext);
            },
            icon: const Icon(Icons.check),
            label: const Text('Apply'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _showTsvImportDialog(BuildContext context) {
    final controller = TextEditingController(text: _tsvExample);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Import TSV'),
        content: SizedBox(
          width: 620,
          child: TextField(
            controller: controller,
            minLines: 12,
            maxLines: 18,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Paste TSV here',
            ),
            keyboardType: TextInputType.multiline,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              try {
                editor.importTsv(controller.text);
                Navigator.pop(dialogContext);
              } on FormatException catch (error) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error.message)));
              }
            },
            icon: const Icon(Icons.upload_file),
            label: const Text('Import'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  static const _tsvExample =
      'name\tTSV Stage\n'
      'category\tCustom Stages\n'
      'best\t18\n'
      'exitEdge\tbottom\n'
      'exitIndex\t3\n'
      '\n'
      'id\trow\tcol\tlength\tdirection\tcolor\ttarget\timage\n'
      'A\t1\t3\t2\tvertical\t#ef4444\ttrue\t\n'
      'B\t5\t1\t2\thorizontal\t#22c55e\tfalse\tassets/vehicles/car_green.png';
}

class _PanelLabel extends StatelessWidget {
  const _PanelLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.white.withValues(alpha: .78)),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    );
  }
}

class _PaletteVehicleCard extends StatelessWidget {
  const _PaletteVehicleCard({required this.template, this.compact = false});

  final VehicleTemplate template;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final preview = Vehicle(
      id: 'P',
      row: 0,
      col: 0,
      length: template.length,
      direction: template.direction,
      color: template.color,
    );
    final label =
        '${template.direction == Direction.horizontal ? 'H' : 'V'}${template.length}';
    return Draggable<VehicleTemplate>(
      data: template,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: template.direction == Direction.horizontal ? 112 : 48,
          height: template.direction == Direction.vertical ? 112 : 48,
          child: VehicleWidget(vehicle: preview),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: .42,
        child: _card(context, preview, label),
      ),
      child: _card(context, preview, label),
    );
  }

  Widget _card(BuildContext context, Vehicle preview, String label) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: .13)),
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 4 : 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: compact ? 54 : 74,
              height: compact ? 30 : 48,
              child: Center(
                child: SizedBox(
                  width: preview.direction == Direction.horizontal
                      ? (compact ? 50 : 68)
                      : 24,
                  height: preview.direction == Direction.vertical
                      ? (compact ? 28 : 44)
                      : 24,
                  child: VehicleWidget(vehicle: preview),
                ),
              ),
            ),
            SizedBox(height: compact ? 2 : 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 13 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrashDropTarget extends StatelessWidget {
  const _TrashDropTarget({
    required this.selectedVehicle,
    required this.onAccept,
  });

  final Vehicle? selectedVehicle;
  final ValueChanged<String> onAccept;

  @override
  Widget build(BuildContext context) {
    final protectsTarget = selectedVehicle?.isTarget == true;
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => true,
      onAcceptWithDetails: (details) => onAccept(details.data),
      builder: (context, candidateData, rejectedData) {
        final active = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 54,
          decoration: BoxDecoration(
            color: active
                ? Colors.redAccent.withValues(alpha: .20)
                : Colors.black.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active
                  ? Colors.redAccent.withValues(alpha: .78)
                  : Colors.white.withValues(alpha: .14),
              width: active ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.delete_outline),
              const SizedBox(width: 10),
              Text(protectsTarget ? 'Target car stays' : 'Drop here to delete'),
            ],
          ),
        );
      },
    );
  }
}

class MiniBoard extends StatelessWidget {
  const MiniBoard({super.key, required this.stage});

  final Stage stage;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 78,
      child: Stack(
        children: [
          CustomPaint(
            size: const Size.square(78),
            painter: BoardPainter(stage: stage),
          ),
          for (final vehicle in stage.vehicles)
            Positioned(
              left: vehicle.col * 13 + 1,
              top: vehicle.row * 13 + 1,
              width:
                  (vehicle.direction == Direction.horizontal
                          ? vehicle.length
                          : 1) *
                      13 -
                  2,
              height:
                  (vehicle.direction == Direction.vertical
                          ? vehicle.length
                          : 1) *
                      13 -
                  2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: vehicle.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Color _parseColor(String hex) {
  final normalized = hex.replaceFirst('#', '');
  return Color(int.parse('ff$normalized', radix: 16));
}
