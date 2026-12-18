import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/localization_extension.dart';
import '../../score/domain/cell_score.dart';
import '../../score/domain/cycle.dart';
import '../../score/presentation/providers.dart';
import '../../widget_sync/domain/widget_chart_generator.dart';
import '../../widget_sync/domain/widget_snapshot.dart';
import '../domain/cell.dart';
import '../domain/cell_coordinate_calculator.dart';

const _faces = ['AF', 'AS', 'NR', 'PA', 'AM', 'ST'];
const _codeWords = [
  'ALPHA',
  'BRAVO',
  'CHARLIE',
  'DELTA',
  'ECHO',
  'FOXTROT',
  'GOLF',
  'HOTEL',
  'JULIET',
  'KILO',
  'LIMA',
  'MIKE',
  'NOVEMBER',
  'PAPA',
  'ROMEO',
  'SIERRA',
];

class WidgetConfigPage extends ConsumerStatefulWidget {
  const WidgetConfigPage({required this.appWidgetId, super.key});

  final int appWidgetId;

  @override
  ConsumerState<WidgetConfigPage> createState() => _WidgetConfigPageState();
}

class _WidgetConfigPageState extends ConsumerState<WidgetConfigPage> {
  final _nameController = TextEditingController(text: 'NR02-GOLF-12');
  String _selectedFace = 'NR';
  String _selectedNum1 = '02';
  String _selectedCode = 'GOLF';
  String _selectedNum2 = '12';
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _loadInitialCell();
  }

  Future<void> _loadInitialCell() async {
    final repository = await ref.read(scoreRepositoryProvider.future);
    final currentCell = await repository.selectedCell();
    final name =
        (currentCell == null || currentCell.name.toUpperCase().contains('DEMO'))
        ? 'NR02-GOLF-12'
        : currentCell.name;
    if (mounted) {
      setState(() {
        _nameController.text = name;
        _setDropdownsFromName(name);
      });
    }
  }

  void _setDropdownsFromName(String name) {
    final cleaned = name.trim().toUpperCase();
    for (final f in _faces) {
      if (cleaned.startsWith(f)) {
        _selectedFace = f;
        break;
      }
    }
    for (final c in _codeWords) {
      if (cleaned.contains(c)) {
        _selectedCode = c;
        break;
      }
    }
    final digits = RegExp(r'\d+').allMatches(cleaned).toList();
    if (digits.isNotEmpty) {
      final d1 = digits[0].group(0) ?? '02';
      _selectedNum1 = d1
          .padLeft(2, '0')
          .substring(d1.length > 2 ? d1.length - 2 : 0);
    }
    if (digits.length > 1) {
      final d2 = digits[1].group(0) ?? '12';
      _selectedNum2 = d2
          .padLeft(2, '0')
          .substring(d2.length > 2 ? d2.length - 2 : 0);
    }
  }

  Future<void> _determineCurrentPosition() async {
    setState(() => _isLocating = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.locationServicesDisabled)),
          );
        }
        setState(() => _isLocating = false);
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.l10n.locationPermissionDenied)),
            );
          }
          setState(() => _isLocating = false);
          return;
        }
      }

      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      final calculatedName = CellCoordinateCalculator.nameFromLocation((
        lat: position.latitude,
        lng: position.longitude,
      ));

      setState(() {
        _nameController.text = calculatedName;
        _setDropdownsFromName(calculatedName);
        _isLocating = false;
      });
    } catch (e) {
      setState(() => _isLocating = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.locationError(e.toString()))),
        );
      }
    }
  }

  Future<void> _saveAndFinish() async {
    final name = _nameController.text.trim().toUpperCase();
    if (name.isEmpty || !CellCoordinateCalculator.isValidName(name)) return;

    try {
      final coords = CellCoordinateCalculator.locationFromName(name);
      final repository = await ref.read(scoreRepositoryProvider.future);
      final cell = Cell(
        id: name,
        name: name,
        latitude: coords.lat,
        longitude: coords.lng,
      );
      await repository.saveCell(cell);

      CellScore? score;
      try {
        final service = ref.read(intelScoreServiceProvider);
        score = await service.fetchCellScore(
          latitude: cell.latitude,
          longitude: cell.longitude,
        );
        await repository.saveScore(score);
      } catch (_) {
        final cycles = await repository.cyclesFor(cell.id);
        if (cycles.isNotEmpty) {
          score = await repository.loadScore(cell.id, cycles.first);
        }
      }

      score ??= CellScore(
        cell: cell,
        cycle: Cycle.containing(DateTime.now()),
        checkpoints: [],
        updatedAt: DateTime.now(),
      );

      final snapshot = WidgetSnapshot.fromCellScore(score);
      final chartPath = await WidgetChartGenerator.generate(snapshot);

      await HomeWidget.saveWidgetData<String>(
        'widget_cell_id_${widget.appWidgetId}',
        name,
      );
      await HomeWidget.saveWidgetData<String>(
        'widget_snapshot_${widget.appWidgetId}',
        snapshot.encode(),
      );
      if (chartPath != null) {
        await HomeWidget.saveWidgetData<String>(
          'widget_chart_path_${widget.appWidgetId}',
          chartPath,
        );
      }

      const channel = MethodChannel('net.mcben.cellscore/widget_config');
      await channel.invokeMethod('finishConfig', {
        'appWidgetId': widget.appWidgetId,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.error(e.toString()))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentName = _nameController.text.trim().toUpperCase();
    final isValid = CellCoordinateCalculator.isValidName(currentName);
    GeoLocation coords;
    try {
      coords = CellCoordinateCalculator.locationFromName(currentName);
    } catch (_) {
      coords = (lat: 0.0, lng: 0.0);
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.configureWidgetCell)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.enterCellNamePrompt,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  IconButton(
                    icon: _isLocating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.my_location,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    tooltip: context.l10n.currentPositionTooltip,
                    onPressed: _isLocating ? null : _determineCurrentPosition,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: context.l10n.cellNameLabel,
                  hintText: context.l10n.cellNameHint,
                  errorText: isValid ? null : context.l10n.invalidCellName,
                  border: const OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.characters,
                onChanged: (val) {
                  setState(() {
                    _setDropdownsFromName(val);
                  });
                },
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n.assistantDropdowns,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _faces.contains(_selectedFace)
                          ? _selectedFace
                          : 'NR',
                      decoration: InputDecoration(
                        labelText: context.l10n.face,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (final f in _faces)
                          DropdownMenuItem(
                            value: f,
                            child: Text(
                              f,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedFace = val;
                            _nameController.text =
                                '$_selectedFace$_selectedNum1-$_selectedCode-$_selectedNum2';
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 65,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _selectedNum1,
                      decoration: InputDecoration(
                        labelText: context.l10n.number1,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (var i = 1; i <= 16; i++)
                          DropdownMenuItem(
                            value: i.toString().padLeft(2, '0'),
                            child: Text(
                              i.toString().padLeft(2, '0'),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedNum1 = val;
                            _nameController.text =
                                '$_selectedFace$_selectedNum1-$_selectedCode-$_selectedNum2';
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _codeWords.contains(_selectedCode)
                          ? _selectedCode
                          : 'GOLF',
                      decoration: InputDecoration(
                        labelText: context.l10n.codeWord,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (final c in _codeWords)
                          DropdownMenuItem(
                            value: c,
                            child: Text(
                              c,
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedCode = val;
                            _nameController.text =
                                '$_selectedFace$_selectedNum1-$_selectedCode-$_selectedNum2';
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 65,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _selectedNum2,
                      decoration: InputDecoration(
                        labelText: context.l10n.number2,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (var i = 0; i <= 15; i++)
                          DropdownMenuItem(
                            value: i.toString().padLeft(2, '0'),
                            child: Text(
                              i.toString().padLeft(2, '0'),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _selectedNum2 = val;
                            _nameController.text =
                                '$_selectedFace$_selectedNum1-$_selectedCode-$_selectedNum2';
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.l10n.calculatedCoordinates,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Lat: ${coords.lat.toStringAsFixed(4)}, Lng: ${coords.lng.toStringAsFixed(4)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: isValid ? _saveAndFinish : null,
                child: Text(context.l10n.saveAndApply),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
