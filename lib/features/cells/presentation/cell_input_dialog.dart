import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/localization_extension.dart';
import '../../score/presentation/providers.dart';
import '../../widget_sync/domain/widget_sync_service.dart';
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

Future<String?> _guessCellByIp() async {
  try {
    final response = await http
        .get(Uri.parse('http://ip-api.com/json/'))
        .timeout(const Duration(seconds: 3));
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['status'] == 'success') {
        final lat = (data['lat'] as num?)?.toDouble();
        final lng = (data['lon'] as num?)?.toDouble();
        if (lat != null && lng != null) {
          return CellCoordinateCalculator.nameFromLocation((
            lat: lat,
            lng: lng,
          ));
        }
      }
    }
  } catch (_) {}
  return null;
}

/// Opens the cell picker.
///
/// Without [appWidgetId] the chosen cell becomes the app's selected cell.
/// With [appWidgetId] only that home-screen widget is assigned to the cell
/// (the app's own selection stays untouched), and the dialog starts with the
/// cell this widget currently shows.
Future<void> showCellInputDialog(
  BuildContext context,
  WidgetRef ref, {
  int? appWidgetId,
}) async {
  final repository = await ref.read(scoreRepositoryProvider.future);
  final currentCell = await repository.selectedCell();
  final widgetCellId = appWidgetId == null
      ? null
      : await WidgetSyncService.cellOfWidget(appWidgetId);
  if (!context.mounted) return;

  String initialName = 'NR02-GOLF-12';
  if (widgetCellId != null) {
    initialName = widgetCellId;
  } else if (currentCell == null ||
      currentCell.name.toUpperCase().contains('DEMO')) {
    final guessed = await _guessCellByIp();
    if (!context.mounted) return;
    if (guessed != null && CellCoordinateCalculator.isValidName(guessed)) {
      initialName = guessed;
    }
  } else {
    initialName = currentCell.name;
  }

  String selectedFace = 'NR';
  String selectedNum1 = '02';
  String selectedCode = 'GOLF';
  String selectedNum2 = '12';

  final cleanedInit = initialName.trim().toUpperCase();
  for (final f in _faces) {
    if (cleanedInit.startsWith(f)) {
      selectedFace = f;
      break;
    }
  }
  for (final c in _codeWords) {
    if (cleanedInit.contains(c)) {
      selectedCode = c;
      break;
    }
  }
  final initDigits = RegExp(r'\d+').allMatches(cleanedInit).toList();
  if (initDigits.isNotEmpty) {
    final d1 = initDigits[0].group(0) ?? '02';
    selectedNum1 = d1
        .padLeft(2, '0')
        .substring(d1.length > 2 ? d1.length - 2 : 0);
  }
  if (initDigits.length > 1) {
    final d2 = initDigits[1].group(0) ?? '12';
    selectedNum2 = d2
        .padLeft(2, '0')
        .substring(d2.length > 2 ? d2.length - 2 : 0);
  }

  final nameController = TextEditingController(text: initialName);
  bool isLocating = false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final currentName = nameController.text.trim().toUpperCase();
        final isValid = CellCoordinateCalculator.isValidName(currentName);
        GeoLocation coords;
        try {
          coords = CellCoordinateCalculator.locationFromName(currentName);
        } catch (_) {
          coords = (lat: 0.0, lng: 0.0);
        }

        void setDropdownsFromName(String name) {
          final cleaned = name.trim().toUpperCase();
          for (final f in _faces) {
            if (cleaned.startsWith(f)) {
              selectedFace = f;
              break;
            }
          }
          for (final c in _codeWords) {
            if (cleaned.contains(c)) {
              selectedCode = c;
              break;
            }
          }
          final digits = RegExp(r'\d+').allMatches(cleaned).toList();
          if (digits.isNotEmpty) {
            final d1 = digits[0].group(0) ?? '02';
            selectedNum1 = d1
                .padLeft(2, '0')
                .substring(d1.length > 2 ? d1.length - 2 : 0);
          }
          if (digits.length > 1) {
            final d2 = digits[1].group(0) ?? '12';
            selectedNum2 = d2
                .padLeft(2, '0')
                .substring(d2.length > 2 ? d2.length - 2 : 0);
          }
        }

        Future<void> determineCurrentPosition() async {
          setState(() => isLocating = true);
          try {
            bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
            if (!serviceEnabled) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(context.l10n.locationServicesDisabled),
                  ),
                );
              }
              setState(() => isLocating = false);
              return;
            }

            LocationPermission permission = await Geolocator.checkPermission();
            if (permission == LocationPermission.denied) {
              permission = await Geolocator.requestPermission();
              if (permission == LocationPermission.denied) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.locationPermissionDenied),
                    ),
                  );
                }
                setState(() => isLocating = false);
                return;
              }
            }

            if (permission == LocationPermission.deniedForever) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      context.l10n.locationPermissionDeniedPermanently,
                    ),
                  ),
                );
              }
              setState(() => isLocating = false);
              return;
            }

            final position = await Geolocator.getCurrentPosition();
            if (!context.mounted) return;
            final calculatedName = CellCoordinateCalculator.nameFromLocation((
              lat: position.latitude,
              lng: position.longitude,
            ));

            setState(() {
              nameController.text = calculatedName;
              setDropdownsFromName(calculatedName);
              isLocating = false;
            });

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.l10n.locationDetermined(calculatedName),
                  ),
                ),
              );
            }
          } catch (e) {
            setState(() => isLocating = false);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(context.l10n.locationError(e.toString())),
                ),
              );
            }
          }
        }

        return AlertDialog(
          title: Text(
            appWidgetId == null
                ? context.l10n.selectCellTitle
                : context.l10n.cellForThisWidget,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      icon: isLocating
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
                      onPressed: isLocating ? null : determineCurrentPosition,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: context.l10n.cellNameLabel,
                    hintText: context.l10n.cellNameHint,
                    errorText: isValid ? null : context.l10n.invalidCellName,
                    border: const OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (val) {
                    setState(() {
                      setDropdownsFromName(val);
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
                        initialValue: _faces.contains(selectedFace)
                            ? selectedFace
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
                              selectedFace = val;
                              nameController.text =
                                  '$selectedFace$selectedNum1-$selectedCode-$selectedNum2';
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
                        initialValue: selectedNum1,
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
                              selectedNum1 = val;
                              nameController.text =
                                  '$selectedFace$selectedNum1-$selectedCode-$selectedNum2';
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _codeWords.contains(selectedCode)
                            ? selectedCode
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
                              selectedCode = val;
                              nameController.text =
                                  '$selectedFace$selectedNum1-$selectedCode-$selectedNum2';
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
                        initialValue: selectedNum2,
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
                              selectedNum2 = val;
                              nameController.text =
                                  '$selectedFace$selectedNum1-$selectedCode-$selectedNum2';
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
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(context.l10n.cancel),
            ),
            FilledButton(
              onPressed: isValid ? () => Navigator.of(context).pop(true) : null,
              child: Text(context.l10n.apply),
            ),
          ],
        );
      },
    ),
  );

  if (confirmed == true) {
    final name = nameController.text.trim().toUpperCase();
    if (name.isNotEmpty && CellCoordinateCalculator.isValidName(name)) {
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
        if (appWidgetId == null) {
          await repository.selectCell(cell.id);
        } else {
          await WidgetSyncService.assignCell(appWidgetId, cell.id);
        }

        // No request here: the dashboard's scheduler fetches missing data for
        // the new cell (single request source). Only show what is stored.
        await WidgetSyncService.sync(repository);

        if (appWidgetId == null) {
          ref.read(selectedCycleIdProvider.notifier).select(null);
          ref.invalidate(dashboardProvider);
          await ref.read(dashboardProvider.future);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.cellSelected(name))),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.saveError(e.toString()))),
          );
        }
      }
    }
  }
}
