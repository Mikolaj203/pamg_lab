import 'dart:io';
import 'dart:convert';
import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';

import 'login.dart';
import 'results.dart';

// Główny ekran z mapą i pomiarem trasy
class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  bool showOrtofoto = false; // false = OSM, true = ortofotomapa
  final MapController mapController = MapController(); // sterowanie mapą
  StreamSubscription<Position>? positionStream; // strumień pozycji GPS
  List<Position> routePoints = []; // zapisane punkty trasy
  bool isMeasuring = false; // czy pomiar trwa

  // Zatrzymanie strumienia GPS przy zamknięciu ekranu
  @override
  void dispose() {
    positionStream?.cancel();
    super.dispose();
  }

  // ----------------------------------------- START POMIARU
  Future<void> startMeasurement() async {
    // Nie startuj drugi raz, jeśli pomiar już trwa
    if (isMeasuring) {
      return;
    }

    // Sprawdzenie, czy lokalizacja w telefonie jest włączona
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lokalizacja telefonu jest wyłączona')),
      );
      return;
    }

    // Sprawdzenie i ewentualne poproszenie o uprawnienia
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Brak uprawnień do udostępnienia lokalizacji'),
        ),
      );
      return;
    }

    // Wyczyszczenie starej trasy i oznaczenie początku pomiaru
    routePoints.clear();
    setState(() {
      isMeasuring = true;
    });

    // Ustawienia GPS: najwyższa dokładność, odczyt co 1 sekundę
    final LocationSettings locationSettings = AndroidSettings(
      accuracy: LocationAccuracy.best,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 1),
    );

    bool firstPosition = true; // do wycentrowania mapy tylko raz

    // Nasłuchiwanie kolejnych pozycji GPS
    positionStream =
        Geolocator.getPositionStream(locationSettings: locationSettings)
            .listen((Position position) {
      if (!isMeasuring) {
        return;
      }
      // Dodanie punktu do trasy i odświeżenie widoku
      setState(() {
        routePoints.add(position);
      });
      // Przy pierwszej pozycji przybliż mapę do użytkownika
      if (firstPosition) {
        mapController.move(
          LatLng(position.latitude, position.longitude),
          17,
        );
        firstPosition = false;
      }
      // Podgląd pozycji w konsoli
      print(
        'Pozycja: '
        '${position.latitude} '
        '${position.longitude} '
        '${position.timestamp}',
      );
    });
  }

  // ----------------------------------------- STOP POMIARU
  void stopMeasurement() {
    // Zatrzymanie strumienia GPS (trasa zostaje na mapie)
    positionStream?.cancel();
    positionStream = null;
    setState(() {
      isMeasuring = false;
    });
    print('Pomiar został zakończony');
    print('Liczba zapisanych punktów: ${routePoints.length}');
  }

  // ----------------------------------------- RESET POMIARU
  void resetMeasurement() {
    // Zatrzymanie GPS i usunięcie trasy
    positionStream?.cancel();
    positionStream = null;
    setState(() {
      isMeasuring = false;
      routePoints.clear();
    });
    print('Pomiar i trasa zostały zresetowane');
  }

  // ----------------------------------------- ZAPIS TRASY DO GEOJSON
  Future<void> saveMeasurement() async {
    // Trasa musi mieć co najmniej 2 punkty
    if (routePoints.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Brak trasy do zapisania')),
      );
      return;
    }
    // Budowa obiektu GeoJSON: linia + szczegóły każdego punktu we właściwościach
    final geoJson = {
      "type": "Feature",
      "properties": {
        "created_at": DateTime.now().toIso8601String(),
        "points_count": routePoints.length,
        "points": routePoints.map((position) {
          return {
            "latitude": position.latitude,
            "longitude": position.longitude,
            "timestamp": position.timestamp.toIso8601String(),
            "accuracy": position.accuracy,
            "altitude": position.altitude,
            "speed": position.speed,
          };
        }).toList(),
      },
      "geometry": {
        "type": "LineString",
        // W GeoJSON kolejność to [długość, szerokość]
        "coordinates": routePoints.map((position) {
          return [position.longitude, position.latitude];
        }).toList(),
      },
    };

    // Ustalenie folderu i nazwy pliku (znaczniki czasu bez znaków specjalnych)
    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now()
        .toString()
        .replaceAll(':', "-")
        .replaceAll('.', '-');

    final file = File('${directory.path}/trasa_$timestamp.geojson');

    // Zapis pliku
    await file.writeAsString(jsonEncode(geoJson));

    if (!mounted) return;

    // Informacja o zapisie wraz ze ścieżką do pliku
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Trasa została zapisana\n${file.path}')),
    );
  }

  // ----------------------------------------- EKSPORT TRAS
  Future<void> exportRoute() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      // Wybór plików .geojson zaczynających się od "trasa_"
      final files = directory
          .listSync()
          .whereType<File>()
          .where(
            (file) =>
                file.path.endsWith('.geojson') &&
                file.path
                    .split(Platform.pathSeparator)
                    .last
                    .startsWith('trasa_'),
          )
          .toList();
      // Brak plików – komunikat
      if (files.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Brak zapisanych tras do wyświetlenia lub eksportu'),
          ),
        );
        return;
      }
      // Otwarcie systemowego okna udostępniania
      await SharePlus.instance.share(
        ShareParams(
          title: 'Eksport tras',
          text: 'Zapisane trasy marszu',
          files: files.map((file) => XFile(file.path)).toList(),
        ),
      );
    } catch (e) {
      // Obsługa błędu eksportu
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Błąd eksportu: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Górny pasek z przełącznikiem mapy i menu użytkownika
      appBar: AppBar(
        title: const Text('WalkTracker'),
        actions: [
          // Przełącznik OSM <-> ortofotomapa
          IconButton(
            icon: Icon(showOrtofoto ? Icons.map : Icons.satellite_alt),
            tooltip: showOrtofoto
                ? 'Przełącz na OSM'
                : 'Przełącz na ortofotomapę',
            onPressed: () {
              setState(() {
                showOrtofoto = !showOrtofoto;
              });
            },
          ),

          // Menu konta z opcją wylogowania
          PopupMenuButton<String>(
            icon: const Icon(Icons.account_circle),
            tooltip: 'Menu',
            onSelected: (value) {
              if (value == 'logout') {
                // Powrót do logowania i usunięcie poprzednich ekranów
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                  (route) => false,
                );
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout),
                    SizedBox(width: 30),
                    Text('Wyloguj'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: Stack(
        children: [
          // Mapa
          FlutterMap(
            mapController: mapController,
            options: const MapOptions(
              initialCenter: LatLng(52.23, 21.05), // start: Warszawa
              initialZoom: 12,
              minZoom: 5,
              maxZoom: 19,
            ),
            children: [
              // Podkład OpenStreetMap
              if (!showOrtofoto)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.pamg_lab',
                  maxZoom: 19,
                ),
              // Podkład ortofotomapy z Geoportalu (usługa WMS)
              if (showOrtofoto)
                TileLayer(
                  wmsOptions: WMSTileLayerOptions(
                    baseUrl:
                        'https://mapy.geoportal.gov.pl/wss/service/PZGIK/ORTO/WMS/StandardResolution',
                    layers: const ['Raster'],
                    format: 'image/jpeg',
                    transparent: false,
                    version: '1.3.0',
                  ),
                  userAgentPackageName: 'com.example.pamg_lab',
                ),

              // Linia trasy (rysowana od 2 punktów, kolor kontrastowy do map)
              PolylineLayer(
                polylines: [
                  if (routePoints.length >= 2)
                    Polyline(
                      points: routePoints
                          .map(
                            (position) =>
                                LatLng(position.latitude, position.longitude),
                          )
                          .toList(),
                      strokeWidth: 5,
                      color: Colors.deepOrange,
                    ),
                ],
              ),

              // Informacja o źródle mapy
              RichAttributionWidget(
                attributions: [
                  if (!showOrtofoto)
                    const TextSourceAttribution('OpenStreetMap contributors'),
                  if (showOrtofoto)
                    const TextSourceAttribution('geoportal.gov.pl'),
                ],
              ),
            ],
          ),
          // Przyciski przybliżania i oddalania
          Positioned(
            right: 15,
            bottom: 90,
            child: Column(
              children: [
                // Przybliż
                FloatingActionButton(
                  heroTag: 'zoom in',
                  mini: true,
                  onPressed: () {
                    mapController.move(
                      mapController.camera.center,
                      mapController.camera.zoom + 1,
                    );
                  },
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                // Oddal
                FloatingActionButton(
                  heroTag: 'zoom out',
                  mini: true,
                  onPressed: () {
                    mapController.move(
                      mapController.camera.center,
                      mapController.camera.zoom - 1,
                    );
                  },
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),
        ],
      ),
      // Dolny pasek z przyciskami sterującymi pomiarem
      bottomNavigationBar: BottomAppBar(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // Start pomiaru
            IconButton(
              icon: const Icon(Icons.play_arrow),
              tooltip: 'Rozpocznij pomiar',
              onPressed: startMeasurement,
            ),
            // Stop pomiaru
            IconButton(
              icon: const Icon(Icons.stop),
              tooltip: 'Zakończ pomiar',
              onPressed: stopMeasurement,
            ),
            // Zapis trasy do pliku
            IconButton(
              icon: const Icon(Icons.save),
              tooltip: 'Zapisz pomiar',
              onPressed: saveMeasurement,
            ),
            // Reset trasy
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Resetuj pomiar',
              onPressed: resetMeasurement,
            ),
            // Przejście do listy zapisanych wyników
            IconButton(
              icon: const Icon(Icons.analytics),
              tooltip: 'Wyniki',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const ResultsPage()),
                );
              },
            ),
            // Eksport zapisanych tras
            IconButton(
              icon: const Icon(Icons.file_download),
              tooltip: 'Eksportuj',
              onPressed: exportRoute,
            ),
          ],
        ),
      ),
    );
  }
}