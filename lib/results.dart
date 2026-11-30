import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';
import 'package:latlong2/latlong.dart';

// Ekran z listą zapisanych tras
class ResultsPage extends StatefulWidget {
  const ResultsPage({super.key});

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  List<File> routeFiles = []; // pliki zapisanych tras
  bool isloading = true; // czy trwa wczytywanie listy

  @override
  void initState() {
    super.initState();
    loadRoutes();
  }

  // Wczytanie plików tras z pamięci aplikacji
  Future<void> loadRoutes() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = directory.listSync().whereType<File>().where((file) {
      final name = file.path.split(Platform.pathSeparator).last;
      // Tylko pliki .geojson o nazwie zaczynającej się od "trasa_"
      return name.toLowerCase().endsWith('.geojson') &&
          name.startsWith('trasa_');
    }).toList();

    // Sortowanie od najnowszej trasy
    files.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );

    if (!mounted) return;

    setState(() {
      routeFiles = files;
      isloading = false;
    });
  }

  // Usunięcie pliku trasy i odświeżenie listy
  Future<void> deleteRoute(File file) async {
    await file.delete();
    await loadRoutes();
  }

  // Zamiana daty na format DD.MM.RRRR GG:MM
  String formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day.$month.$year $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Pasek z przyciskiem powrotu do mapy
      appBar: AppBar(
        title: const Text('Zapisane wyniki'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Wróć do mapy',
          onPressed: () {
            Navigator.popUntil(context, (route) => route.isFirst);
          },
        ),
      ),
      // Trzy stany: ładowanie / pusta lista / lista tras
      body: isloading
          ? const Center(child: CircularProgressIndicator())
          : routeFiles.isEmpty
              ? const Center(
                  child: Text(
                    'Brak zapisanych tras',
                    style: TextStyle(fontSize: 20),
                  ),
                )
              : ListView.builder(
                  itemCount: routeFiles.length,
                  itemBuilder: (context, index) {
                    final file = routeFiles[index];
                    final fileName =
                        file.path.split(Platform.pathSeparator).last;

                    // Pojedynczy wiersz listy = jedna trasa
                    return ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Colors.teal,
                        child: Icon(Icons.route, color: Colors.white),
                      ),
                      title: Text(
                        fileName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(formatDate(file.lastModifiedSync())),
                      // Przycisk usuwania z potwierdzeniem
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) {
                              return AlertDialog(
                                title: const Text('Usuń trasę'),
                                content: const Text(
                                    'Czy na pewno chcesz usunąć trasę?'),
                                actions: [
                                  // Anulowanie usuwania
                                  TextButton(
                                    onPressed: () {
                                      Navigator.pop(context);
                                    },
                                    child: const Text('Anuluj'),
                                  ),
                                  // Potwierdzenie usuwania
                                  TextButton(
                                    onPressed: () async {
                                      Navigator.pop(context);
                                      await deleteRoute(file);
                                    },
                                    child: const Text('Usuń'),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                      // Kliknięcie otwiera szczegóły trasy
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                RouteDetailsPage(filePath: file.path),
                          ),
                        );
                      },
                    );
                  },
                ),
    );
  }
}

// Ekran szczegółów jednej trasy: mapa + statystyki
class RouteDetailsPage extends StatefulWidget {
  final String filePath; // ścieżka do pliku GeoJSON
  const RouteDetailsPage({super.key, required this.filePath});

  @override
  State<RouteDetailsPage> createState() => _RouteDetailsPageState();
}

class _RouteDetailsPageState extends State<RouteDetailsPage> {
  List<LatLng> routePoints = []; // punkty trasy do narysowania
  double distance = 0.0; // dystans w metrach
  Duration duration = Duration.zero; // czas trwania trasy
  double averageSpeed = 0.0; // średnia prędkość w km/h
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadRoute();
  }

  // Wczytanie pliku i obliczenie statystyk
  Future<void> loadRoute() async {
    try {
      // Odczyt i dekodowanie pliku GeoJSON
      final file = File(widget.filePath);
      final content = await file.readAsString();
      final geoJson = jsonDecode(content);

      // Lista punktów zapisana we właściwościach
      final pointsData = geoJson['properties']['points'] as List;

      // Zamiana punktów na współrzędne LatLng
      final points = pointsData
          .map(
            (point) => LatLng(
              (point['latitude'] as num).toDouble(),
              (point['longitude'] as num).toDouble(),
            ),
          )
          .toList();

      // Suma odległości między kolejnymi punktami (w metrach)
      final distanceCalculator = const Distance();
      double totalDistance = 0.0;

      for (int i = 1; i < points.length; i++) {
        totalDistance += distanceCalculator.as(
          LengthUnit.Meter,
          points[i - 1],
          points[i],
        );
      }

      // Odczyt znaczników czasu punktów
      final timestamps = pointsData
          .map((point) => point['timestamp'])
          .where((timestamp) => timestamp != null)
          .map((timestamp) => DateTime.parse(timestamp.toString()))
          .toList();

      // Czas trwania = ostatni znacznik minus pierwszy
      Duration tripDuration = Duration.zero;
      if (timestamps.length >= 2) {
        tripDuration = timestamps.last.difference(timestamps.first);
      }

      // Średnia prędkość: m/s przeliczone na km/h (mnożenie przez 3,6)
      double speed = 0.0;
      if (tripDuration.inSeconds > 0) {
        speed = (totalDistance / tripDuration.inSeconds) * 3.6;
      }

      if (!mounted) return;
      setState(() {
        routePoints = points;
        distance = totalDistance;
        duration = tripDuration;
        averageSpeed = speed;
        isLoading = false;
      });
    } catch (e) {
      // Błąd wczytywania – pokaż komunikat o niepoprawnych danych
      print('Błąd wczytywania strony: $e');
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  // Formatowanie czasu, np. "1 h 5 min 3 s"
  String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '$hours h $minutes min $seconds s';
    }
    return '$minutes min $seconds s';
  }

  @override
  Widget build(BuildContext context) {
    // Wskaźnik ładowania
    if (isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Za mało danych do pokazania trasy
    if (routePoints.length < 2) {
      return Scaffold(
        appBar: AppBar(title: const Text('Wynik nieprawidłowy')),
        body: const Center(
          child: Text('Brak wystarczającej ilości danych trasy'),
        ),
      );
    }

    // Mapa wycentrowana na początku trasy
    final center = routePoints.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wyniki trasy'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Zamknij',
          onPressed: () {
            Navigator.popUntil(context, (route) => route.isFirst);
          },
        ),
      ),
      body: Column(
        children: [
          // Górna połowa: mapa z narysowaną trasą
          Expanded(
            child: FlutterMap(
              options: MapOptions(initialCenter: center, initialZoom: 15),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.pamg_lab',
                  maxZoom: 19,
                ),
                // Linia trasy w tym samym kolorze co na ekranie mapy
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: routePoints,
                      strokeWidth: 5,
                      color: Colors.deepOrange,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Dolna połowa: statystyki trasy
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Statystyki trasy',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 35),

                  // Trzy kafelki: dystans, czas, średnia prędkość
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _Statistic(
                        icon: Icons.route,
                        title: 'Odległość',
                        value: '${(distance / 1000).toStringAsFixed(2)} km',
                      ),
                      _Statistic(
                        icon: Icons.timer,
                        title: 'Czas',
                        value: formatDuration(duration),
                      ),
                      _Statistic(
                        icon: Icons.speed,
                        title: 'Średnia prędkość',
                        value: '${averageSpeed.toStringAsFixed(2)} km/h',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Pojedynczy kafelek statystyki: ikona, nazwa i wartość
class _Statistic extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _Statistic({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 35, color: Colors.teal),
          const SizedBox(height: 8),
          Text(title, textAlign: TextAlign.center),
          const SizedBox(height: 5),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}