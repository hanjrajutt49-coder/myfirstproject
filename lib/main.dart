// lib/main.dart - 5-Lane Highway Game
import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const HighwayGameApp());
}

class HighwayGameApp extends StatelessWidget {
  const HighwayGameApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '5-Lane Highway Game',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.blueGrey[900],
      ),
      home: const GamePage(),
    );
  }
}

class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with TickerProviderStateMixin {
  // 5 lanes (0-4)
  static const int laneCount = 5;
  int playerLane = 2;
  int targetLane = 2;

  // Lane animation
  late AnimationController _laneAnimController;
  late Animation<double> _laneAnim;

  // Jump animation
  late AnimationController _jumpController;
  double jumpHeight = 0.0;
  bool isJumping = false;
  bool jumpOnCooldown = false;

  // Jumps system - STARTS WITH 3, INCREASES OVER TIME
  int availableJumps = 3;
  int maxJumps = 10;
  Duration jumpCooldown = const Duration(milliseconds: 600);
  Timer? _jumpRechargeTimer;
  Timer? _difficultyTimer;

  // Player size
  final double playerWidthFrac = 0.12;
  final double playerHeightFrac = 0.15;

  // Enemy cars - RANDOM ON ALL 5 LANES
  final List<EnemyCar> enemies = [];
  Timer? _spawnTimer;
  Random _rand = Random();

  // Game loop
  late Ticker _ticker;
  double elapsedSeconds = 0.0;
  double gameSpeed = 0.3;
  double baseSpawnMs = 1000;

  // SCORE & BEST SCORE
  int score = 0;
  int bestScore = 0;

  // State
  bool isRunning = false;
  bool isGameOver = false;

  // Road animation
  late AnimationController _roadAnimController;

  // UI animations
  late AnimationController _uiAnimController;

  // Keyboard
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();

    // Lane animation for smooth lane changes
    _laneAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _laneAnim = CurvedAnimation(parent: _laneAnimController, curve: Curves.easeInOut);

    // Jump animation (rise and fall)
    _jumpController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _jumpController.addListener(() {
      final t = _jumpController.value;
      final height = sin(pi * t); // Smooth rise and fall
      setState(() {
        jumpHeight = height;
        isJumping = height > 0.1;
      });
    });

    // Road animation
    _roadAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();

    // UI animation for button effects
    _uiAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat();

    // Game loop ticker
    _ticker = createTicker(_onTick)..start();

    _startGame();

    // Keyboard listener
    RawKeyboard.instance.addListener(_handleRawKey);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _spawnTimer?.cancel();
    _jumpRechargeTimer?.cancel();
    _difficultyTimer?.cancel();
    _laneAnimController.dispose();
    _jumpController.dispose();
    _roadAnimController.dispose();
    _uiAnimController.dispose();
    RawKeyboard.instance.removeListener(_handleRawKey);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleRawKey(RawKeyEvent e) {
    if (e is RawKeyDownEvent) {
      final key = e.logicalKey;
      // W = Move forward (up)
      if (key == LogicalKeyboardKey.keyW) {
        _moveForward();
      }
      // A = Move left
      else if (key == LogicalKeyboardKey.keyA || key == LogicalKeyboardKey.arrowLeft) {
        _moveLeft();
      }
      // D = Move right
      else if (key == LogicalKeyboardKey.keyD || key == LogicalKeyboardKey.arrowRight) {
        _moveRight();
      }
      // S = Move backward (down)
      else if (key == LogicalKeyboardKey.keyS) {
        _moveBackward();
      }
      // SPACE = Jump
      else if (key == LogicalKeyboardKey.space) {
        _tryJump();
      }
    }
  }

  void _startGame() {
    setState(() {
      enemies.clear();
      playerLane = 2;
      targetLane = 2;
      score = 0;
      elapsedSeconds = 0.0;
      gameSpeed = 0.3;
      isRunning = true;
      isGameOver = false;
      availableJumps = 3; // START WITH LIMITED JUMPS
      baseSpawnMs = 1000;
    });

    // Spawn enemies periodically
    _spawnTimer?.cancel();
    _spawnTimer = Timer.periodic(Duration(milliseconds: baseSpawnMs.toInt()), (_) {
      _spawnEnemy();
    });

    // GIVE MORE JUMPS GRADUALLY OVER TIME
    _jumpRechargeTimer?.cancel();
    _jumpRechargeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      setState(() {
        if (availableJumps < maxJumps) {
          availableJumps += 1;
        }
      });
    });

    // INCREASE DIFFICULTY OVER TIME
    _difficultyTimer?.cancel();
    _difficultyTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      setState(() {
        gameSpeed += 0.03;
        baseSpawnMs = max(400, baseSpawnMs - 40);
        _spawnTimer?.cancel();
        _spawnTimer = Timer.periodic(
          Duration(milliseconds: baseSpawnMs.toInt()),
          (_) => _spawnEnemy(),
        );
      });
    });

    FocusScope.of(context).requestFocus(_focusNode);
  }

  void _endGame() {
    _spawnTimer?.cancel();
    _jumpRechargeTimer?.cancel();
    _difficultyTimer?.cancel();
    setState(() {
      isRunning = false;
      isGameOver = true;
      if (score > bestScore) bestScore = score;
    });
  }

  void _restart() {
    _startGame();
  }

  void _onTick(Duration d) {
    if (!isRunning) return;

    final dt = 1.0 / 60.0;
    setState(() {
      elapsedSeconds += dt;

      // Move enemies
      for (var enemy in enemies) {
        enemy.y += gameSpeed * dt;
      }

      // Remove off-screen enemies and score
      enemies.removeWhere((enemy) {
        if (enemy.y > 1.1) {
          score += 1;
          return true;
        }
        return false;
      });

      // Lane animation
      if (!_laneAnimController.isAnimating && playerLane != targetLane) {
        _laneAnimController.forward(from: 0.0).then((_) {
          setState(() {
            playerLane = targetLane;
          });
        });
      }
    });

    // Collision detection
    _checkCollisions();
  }

  void _checkCollisions() {
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return;

    final screenW = mq.size.width;
    final screenH = mq.size.height;
    final roadRect = _getRoadRect(screenW, screenH);
    final laneCenters = _getLaneCenters(roadRect);

    final pW = playerWidthFrac * screenW;
    final pH = playerHeightFrac * screenH;
    final currentX = _getPlayerX(laneCenters);
    final baseTop = screenH - pH - 30;
    final playerTop = baseTop - (jumpHeight * screenH * 0.3);

    final playerRect = Rect.fromLTWH(currentX - pW / 2, playerTop, pW, pH);

    for (var enemy in enemies) {
      final eW = enemy.widthFrac * screenW;
      final eH = enemy.heightFrac * screenH;
      final ex = laneCenters[enemy.lane] - eW / 2;
      final ey = enemy.y * screenH;
      final enemyRect = Rect.fromLTWH(ex, ey, eW, eH);

      if (playerRect.overlaps(enemyRect)) {
        // JUMPING ALLOWS PLAYER TO AVOID ENEMY CARS
        if (!isJumping || jumpHeight < 0.4) {
          _endGame();
          return;
        }
      }
    }
  }

  Rect _getRoadRect(double screenW, double screenH) {
    final roadWidth = min(screenW * 0.9, 1000.0);
    final left = (screenW - roadWidth) / 2;
    return Rect.fromLTRB(left, screenH * 0.05, left + roadWidth, screenH);
  }

  List<double> _getLaneCenters(Rect roadRect) {
    final laneW = roadRect.width / laneCount;
    return List.generate(laneCount, (i) => roadRect.left + laneW * (i + 0.5));
  }

  double _getPlayerX(List<double> centers) {
    final startX = centers[playerLane];
    final endX = centers[targetLane];
    final t = _laneAnimController.isAnimating ? _laneAnim.value : 1.0;
    return ui.lerpDouble(startX, endX, t) ?? startX;
  }

  void _moveLeft() {
    if (!isRunning || isGameOver) return;
    setState(() {
      targetLane = max(0, targetLane - 1);
      _laneAnimController.forward(from: 0.0);
    });
  }

  void _moveRight() {
    if (!isRunning || isGameOver) return;
    setState(() {
      targetLane = min(laneCount - 1, targetLane + 1);
      _laneAnimController.forward(from: 0.0);
    });
  }

  void _moveForward() {
    // Move forward (up the screen) - handled by game loop, visual only
    // This can be used for acceleration effect or just for UI feedback
  }

  void _moveBackward() {
    // Move backward (down the screen) - handled by game loop, visual only
    // This can be used for deceleration effect or just for UI feedback
  }

  void _tryJump() {
    if (!isRunning || isGameOver) return;
    if (availableJumps <= 0 || jumpOnCooldown) return;

    setState(() {
      availableJumps -= 1;
      jumpOnCooldown = true;
    });

    _jumpController.forward(from: 0.0);

    Future.delayed(jumpCooldown, () {
      if (mounted) {
        setState(() {
          jumpOnCooldown = false;
        });
      }
    });
  }

  void _spawnEnemy() {
    if (!isRunning || isGameOver) return;
    // ENEMY CARS COME RANDOMLY ON ALL 5 LANES
    final lane = _rand.nextInt(laneCount);
    final widthFrac = 0.09 + _rand.nextDouble() * 0.06;
    final heightFrac = 0.12 + _rand.nextDouble() * 0.05;
    final color = _getRandomColor();

    setState(() {
      enemies.add(EnemyCar(
        lane: lane,
        y: -0.15,
        widthFrac: widthFrac,
        heightFrac: heightFrac,
        color: color,
      ));
    });
  }

  Color _getRandomColor() {
    final colors = [
      Colors.redAccent,
      Colors.orangeAccent,
      Colors.blueAccent,
      Colors.greenAccent,
      Colors.purpleAccent,
      Colors.pinkAccent,
    ];
    return colors[_rand.nextInt(colors.length)];
  }

  void _handleKeyEvent(RawKeyEvent event) {
    if (event is RawKeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyA) {
        _moveLeft();
      } else if (event.logicalKey == LogicalKeyboardKey.keyD) {
        _moveRight();
      } else if (event.logicalKey == LogicalKeyboardKey.space) {
        _tryJump();
      } else if (event.logicalKey == LogicalKeyboardKey.keyW) {
        _moveForward();
      } else if (event.logicalKey == LogicalKeyboardKey.keyS) {
        _moveBackward();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    FocusScope.of(context).requestFocus(_focusNode);

    final screen = MediaQuery.of(context).size;
    final roadRect = _getRoadRect(screen.width, screen.height);
    final laneCenters = _getLaneCenters(roadRect);

    final pW = playerWidthFrac * screen.width;
    final pH = playerHeightFrac * screen.height;
    final currentX = _getPlayerX(laneCenters);
    final baseTop = screen.height - pH - 30;
    final playerTop = baseTop - (jumpHeight * screen.height * 0.3);

    return Scaffold(
      body: RawKeyboardListener(
        focusNode: _focusNode,
        onKey: _handleKeyEvent,
        child: Stack(
          children: [
            // Sky gradient
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [const Color(0xFF87CEEB), const Color(0xFFE0F6FF)],
                ),
              ),
            ),

            // Scenery
            CustomPaint(
              painter: SceneryPainter(),
              size: Size.infinite,
            ),

            // Road with 5 lanes
            Positioned.fromRect(
              rect: roadRect,
              child: AnimatedBuilder(
                animation: _roadAnimController,
                builder: (_, __) {
                  return CustomPaint(
                    painter: RoadPainter(
                      lanes: laneCount,
                      animationValue: _roadAnimController.value,
                    ),
                    size: Size.infinite,
                  );
                },
              ),
            ),

            // Enemy cars on random lanes
            ...enemies.map((enemy) {
              final eW = enemy.widthFrac * screen.width;
              final eH = enemy.heightFrac * screen.height;
              final ex = laneCenters[enemy.lane] - eW / 2;
              final ey = enemy.y * screen.height;
              return Positioned(
                left: ex,
                top: ey,
                width: eW,
                height: eH,
                child: EnemyCarPainter(color: enemy.color),
              );
            }).toList(),

            // Player car with enhanced shadow and animation
            Positioned(
              left: currentX - pW / 2,
              top: playerTop,
              width: pW,
              height: pH,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Enhanced shadow with blur
                  Positioned(
                    bottom: -pH * 0.12,
                    child: Opacity(
                      opacity: max(0.15, (1.0 - jumpHeight) * 0.8),
                      child: Transform.scale(
                        scale: max(0.6, 1.0 - jumpHeight * 0.4),
                        child: Container(
                          width: pW * 0.85,
                          height: pH * 0.18,
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(pW * 0.25),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.4),
                                blurRadius: 8,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Player car
                  CustomPaint(
                    painter: PlayerCarPainter(),
                    size: Size(pW, pH),
                  ),
                ],
              ),
            ),

            // Enhanced HUD with better styling
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Left HUD: Score and Best Score
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.cyan.withOpacity(0.5),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.cyan.withOpacity(0.2),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.flag, color: Colors.yellow, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                'SCORE',
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$score',
                            style: const TextStyle(
                              color: Colors.yellowAccent,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.star, color: Colors.amber, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                'BEST: $bestScore',
                                style: TextStyle(
                                  color: Colors.amber,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Right HUD: Jumps and Time
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.cyan.withOpacity(0.5),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.cyan.withOpacity(0.2),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.flash_on,
                                color: availableJumps == 0 ? Colors.red : Colors.lightGreenAccent,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'JUMPS',
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$availableJumps',
                            style: TextStyle(
                              color: availableJumps == 0
                                  ? Colors.red
                                  : Colors.lightGreenAccent,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.timer, color: Colors.cyan, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                '${elapsedSeconds.toInt()}s',
                                style: const TextStyle(
                                  color: Colors.cyan,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // On-screen control buttons
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildControlButton('LEFT\n(A)', Icons.arrow_back, _moveLeft),
                  _buildControlButton(
                    'JUMP\n(SPACE)',
                    Icons.arrow_upward,
                    _tryJump,
                    isActive: availableJumps > 0 && !jumpOnCooldown,
                  ),
                  _buildControlButton('RIGHT\n(D)', Icons.arrow_forward, _moveRight),
                ],
              ),
            ),

            // Keyboard controls hint
            Positioned(
              bottom: 110,
              left: 16,
              right: 16,
              child: Center(
                child: Text(
                  'W=Forward  A=Left  D=Right  S=Backward  SPACE=Jump',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ),
            ),

            // Game Over screen with enhanced styling
            if (isGameOver)
              Container(
                color: Colors.black.withOpacity(0.5),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.redAccent.withOpacity(0.8),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.redAccent.withOpacity(0.3),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Game Over title with animation
                        Text(
                          '⚠ GAME OVER ⚠',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 42,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                            shadows: [
                              Shadow(
                                color: Colors.red,
                                blurRadius: 10,
                                offset: Offset(0, 0),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Score display
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade900,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade700),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'FINAL SCORE',
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 12,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '$score',
                                style: const TextStyle(
                                  color: Colors.yellow,
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Best score
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade900,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade700),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'BEST SCORE',
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 12,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              Text(
                                '$bestScore',
                                style: const TextStyle(
                                  color: Colors.lightGreenAccent,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Prominent RESTART button with gradient
                        GestureDetector(
                          onTap: _restart,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFF00D84B),
                                  const Color(0xFF00A838),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.green.withOpacity(0.5),
                                  blurRadius: 15,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.restart_alt, color: Colors.white, size: 24),
                                SizedBox(width: 8),
                                Text(
                                  'RESTART GAME',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButton(
    String label,
    IconData icon,
    VoidCallback onTap, {
    bool isActive = true,
  }) {
    return GestureDetector(
      onTap: isActive ? onTap : null,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isActive
                ? [
                    const Color(0xFF00B4D8),
                    const Color(0xFF0096C7),
                  ]
                : [Colors.grey.shade700, Colors.grey.shade800],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? Colors.cyanAccent : Colors.grey.shade600,
            width: 2.5,
          ),
          boxShadow: [
            BoxShadow(
              color: isActive
                  ? Colors.cyanAccent.withOpacity(0.6)
                  : Colors.black.withOpacity(0.3),
              blurRadius: 12,
              spreadRadius: 1,
              offset: const Offset(0, 4),
            ),
            if (isActive)
              BoxShadow(
                color: Colors.cyan.withOpacity(0.2),
                blurRadius: 20,
                spreadRadius: 3,
              ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isActive ? Colors.white : Colors.grey.shade500,
              size: 28,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isActive ? Colors.white : Colors.grey.shade500,
                fontSize: 9,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Models ----------

class EnemyCar {
  int lane;
  double y;
  double widthFrac;
  double heightFrac;
  Color color;

  EnemyCar({
    required this.lane,
    required this.y,
    required this.widthFrac,
    required this.heightFrac,
    required this.color,
  });
}

// ---------- Painters ----------

class RoadPainter extends CustomPainter {
  final int lanes;
  final double animationValue;

  RoadPainter({required this.lanes, required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    // Road background with gradient
    final roadGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        const Color(0xFF2A2A2A),
        const Color(0xFF3A3A3A),
        const Color(0xFF2A2A2A),
      ],
    );
    final roadPaint = Paint()
      ..shader = roadGradient.createShader(
        Rect.fromLTWH(0, 0, size.width, size.height),
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), roadPaint);

    // Lane dividers with smooth animation and glow effect
    final laneWidth = size.width / lanes;

    // Glow effect behind dividers
    final glowPaint = Paint()
      ..color = Colors.white.withOpacity(0.15)
      ..strokeWidth = 6;

    for (int i = 1; i < lanes; i++) {
      final x = laneWidth * i;
      final dashLen = 22.0;
      final gap = 18.0;
      final cycle = dashLen + gap;
      final offset = (animationValue * cycle) % cycle;

      double y = -cycle + offset;
      while (y < size.height) {
        // Glow effect
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y + dashLen),
          glowPaint,
        );
        y += cycle;
      }
    }

    // Main lane dividers with bright white color
    final dividerPaint = Paint()
      ..color = Colors.white.withOpacity(0.85)
      ..strokeWidth = 2.5;

    for (int i = 1; i < lanes; i++) {
      final x = laneWidth * i;
      final dashLen = 22.0;
      final gap = 18.0;
      final cycle = dashLen + gap;
      final offset = (animationValue * cycle) % cycle;

      double y = -cycle + offset;
      while (y < size.height) {
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y + dashLen),
          dividerPaint,
        );
        y += cycle;
      }
    }

    // Road edges with yellow markings
    final edgePaint = Paint()..color = Colors.yellow.withOpacity(0.9);
    canvas.drawRect(Rect.fromLTWH(0, 0, 3, size.height), edgePaint);
    canvas.drawRect(
      Rect.fromLTWH(size.width - 3, 0, 3, size.height),
      edgePaint,
    );

    // Center line glow effect
    final centerGlow = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.1)
      ..blendMode = BlendMode.screen;
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.48, 0, size.width * 0.04, size.height),
      centerGlow,
    );

    // Subtle road texture
    final texturePaint = Paint()
      ..color = Colors.black.withOpacity(0.05)
      ..strokeWidth = 1;
    for (int i = 0; i < size.height ~/ 20; i++) {
      if (i % 2 == 0) {
        canvas.drawLine(
          Offset(0, i * 20.0),
          Offset(size.width, i * 20.0),
          texturePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(RoadPainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}

class SceneryPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Trees on both sides
    final treePaint = Paint()..color = const Color(0xFF1B5E20);
    for (int i = 0; i < 5; i++) {
      final x = size.width * 0.05 + i * 50;
      final y = size.height * 0.6;
      _drawTree(canvas, x, y, 40, treePaint);
    }

    for (int i = 0; i < 5; i++) {
      final x = size.width * 0.95 - i * 50;
      final y = size.height * 0.65;
      _drawTree(canvas, x, y, 35, treePaint);
    }
  }

  void _drawTree(Canvas canvas, double x, double y, double size, Paint paint) {
    canvas.drawRect(
      Rect.fromCenter(center: Offset(x, y), width: size * 0.2, height: size * 0.5),
      Paint()..color = const Color(0xFF4E342E),
    );
    final path = Path();
    path.moveTo(x, y - size * 0.6);
    path.lineTo(x - size * 0.4, y);
    path.lineTo(x + size * 0.4, y);
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(SceneryPainter oldDelegate) => false;
}

class PlayerCarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bodyPaint = Paint()..color = const Color(0xFFFF2C2C);
    final darkPaint = Paint()..color = const Color(0xFFCC0000);
    final windowPaint = Paint()..color = Colors.cyan.withOpacity(0.6);
    final wheelPaint = Paint()..color = Colors.black;
    final rimPaint = Paint()
      ..color = Colors.grey.shade400
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;

    final w = size.width;
    final h = size.height;

    // Shadow (drawn below the car for depth)
    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.92),
        width: w * 0.75,
        height: h * 0.1,
      ),
      shadowPaint,
    );

    // Main body with 3D effect
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.1, h * 0.32, w * 0.8, h * 0.42),
        Radius.circular(w * 0.12),
      ),
      bodyPaint,
    );

    // Dark accent stripe
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.48, h * 0.32, w * 0.06, h * 0.42),
        Radius.circular(w * 0.03),
      ),
      darkPaint,
    );

    // Front hood (pointed)
    final hood = Path();
    hood.moveTo(w * 0.5, h * 0.05);
    hood.lineTo(w * 0.88, h * 0.32);
    hood.lineTo(w * 0.12, h * 0.32);
    hood.close();
    canvas.drawPath(hood, bodyPaint);

    // Roof/cabin with gradient effect
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.25, h * 0.12, w * 0.5, h * 0.24),
        Radius.circular(w * 0.08),
      ),
      bodyPaint,
    );

    // Windows - front and rear
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.3, h * 0.15, w * 0.16, h * 0.16),
        Radius.circular(4),
      ),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.54, h * 0.15, w * 0.16, h * 0.16),
        Radius.circular(4),
      ),
      windowPaint,
    );

    // Mirrors
    final mirrorPaint = Paint()..color = Colors.grey.shade600;
    canvas.drawRect(Rect.fromLTWH(w * 0.2, h * 0.2, w * 0.04, h * 0.08), mirrorPaint);
    canvas.drawRect(Rect.fromLTWH(w * 0.76, h * 0.2, w * 0.04, h * 0.08), mirrorPaint);

    // Headlights - bright and glowing
    final headlightPaint = Paint()..color = Colors.yellow;
    final headlightGlow = Paint()
      ..color = Colors.yellow.withOpacity(0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

    canvas.drawCircle(Offset(w * 0.2, h * 0.36), w * 0.08, headlightGlow);
    canvas.drawCircle(Offset(w * 0.2, h * 0.36), w * 0.075, headlightPaint);
    canvas.drawCircle(Offset(w * 0.8, h * 0.36), w * 0.08, headlightGlow);
    canvas.drawCircle(Offset(w * 0.8, h * 0.36), w * 0.075, headlightPaint);

    // Bumper/grille
    final bumperPaint = Paint()..color = Colors.grey.shade800;
    canvas.drawRect(Rect.fromLTWH(w * 0.35, h * 0.28, w * 0.3, h * 0.04), bumperPaint);

    // Wheels with detail
    for (double wheelX in [w * 0.28, w * 0.72]) {
      // Tire
      canvas.drawCircle(Offset(wheelX, h * 0.8), w * 0.12, wheelPaint);
      // Rim
      canvas.drawCircle(Offset(wheelX, h * 0.8), w * 0.07, rimPaint);
      // Center cap
      canvas.drawCircle(
        Offset(wheelX, h * 0.8),
        w * 0.025,
        Paint()..color = Colors.grey.shade300,
      );
    }

    // Body shine/gloss effect
    final glossPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white.withOpacity(0.3), Colors.transparent],
      ).createShader(Rect.fromLTWH(w * 0.15, h * 0.15, w * 0.5, h * 0.2));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.2, h * 0.16, w * 0.6, h * 0.14),
        Radius.circular(w * 0.05),
      ),
      glossPaint,
    );
  }

  @override
  bool shouldRepaint(PlayerCarPainter oldDelegate) => false;
}

class EnemyCarPainter extends StatelessWidget {
  final Color color;

  const EnemyCarPainter({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _EnemyCarPainterDelegate(color: color),
      size: Size.infinite,
    );
  }
}

class _EnemyCarPainterDelegate extends CustomPainter {
  final Color color;

  _EnemyCarPainterDelegate({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final bodyPaint = Paint()..color = color;
    final darkPaint = Paint()..color = Color.alphaBlend(Colors.black.withOpacity(0.3), color);
    final windowPaint = Paint()..color = Colors.blueGrey.withOpacity(0.5);
    final wheelPaint = Paint()..color = Colors.black;
    final rimPaint = Paint()
      ..color = Colors.grey.shade300
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025;

    final w = size.width;
    final h = size.height;

    // Shadow effect
    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.92),
        width: w * 0.75,
        height: h * 0.08,
      ),
      shadowPaint,
    );

    // Draw car facing down (using rotation)
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(pi);
    canvas.translate(-w / 2, -h / 2);

    // Main body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.1, h * 0.32, w * 0.8, h * 0.42),
        Radius.circular(w * 0.12),
      ),
      bodyPaint,
    );

    // Dark stripe
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.48, h * 0.32, w * 0.06, h * 0.42),
        Radius.circular(w * 0.03),
      ),
      darkPaint,
    );

    // Hood
    final hood = Path();
    hood.moveTo(w * 0.5, h * 0.05);
    hood.lineTo(w * 0.88, h * 0.32);
    hood.lineTo(w * 0.12, h * 0.32);
    hood.close();
    canvas.drawPath(hood, bodyPaint);

    // Roof
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.25, h * 0.12, w * 0.5, h * 0.24),
        Radius.circular(w * 0.08),
      ),
      bodyPaint,
    );

    // Windows
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.3, h * 0.15, w * 0.16, h * 0.16),
        Radius.circular(3),
      ),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.54, h * 0.15, w * 0.16, h * 0.16),
        Radius.circular(3),
      ),
      windowPaint,
    );

    // Headlights
    final headlightPaint = Paint()..color = Colors.orangeAccent;
    canvas.drawCircle(Offset(w * 0.2, h * 0.36), w * 0.075, headlightPaint);
    canvas.drawCircle(Offset(w * 0.8, h * 0.36), w * 0.075, headlightPaint);

    // Wheels
    for (double wheelX in [w * 0.28, w * 0.72]) {
      canvas.drawCircle(Offset(wheelX, h * 0.8), w * 0.12, wheelPaint);
      canvas.drawCircle(Offset(wheelX, h * 0.8), w * 0.07, rimPaint);
    }

    canvas.restore();

    // Gloss effect overlay
    final glossPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white.withOpacity(0.2), Colors.transparent],
      ).createShader(Rect.fromLTWH(w * 0.15, h * 0.15, w * 0.5, h * 0.15));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.2, h * 0.16, w * 0.6, h * 0.12),
        Radius.circular(w * 0.05),
      ),
      glossPaint,
    );
  }

  @override
  bool shouldRepaint(_EnemyCarPainterDelegate oldDelegate) =>
      oldDelegate.color != color;
}

