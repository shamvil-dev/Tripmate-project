import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:temporal_zodiac/models/place.dart';
import 'package:temporal_zodiac/services/home/places_repository.dart';

class HomeProvider extends ChangeNotifier {
  final PlacesRepository googlePlacesRepository;
  bool _isInitialized = false;

  HomeProvider({required this.googlePlacesRepository});

  List<Place> _nearbyPlaces = [];
  List<Place> _popularPlaces = [];
  List<Place> _searchResults = [];
  bool _isLoading = false;
  String? _error;

  List<Place> get nearbyPlaces => _nearbyPlaces;
  List<Place> get popularPlaces => _popularPlaces;
  List<Place> get searchResults => _searchResults;
  bool get isLoading => _isLoading;
  String? get error => _error;
  LocationPermission _locationPermission = LocationPermission.unableToDetermine;
  LocationPermission get locationPermission => _locationPermission;

  Future<bool> checkAndRequestLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _error = "Location services are disabled. Please enable GPS.";
      notifyListeners();
      return false;
    }

    _locationPermission = await Geolocator.checkPermission();
    if (_locationPermission == LocationPermission.denied) {
      _locationPermission = await Geolocator.requestPermission();
    }

    if (_locationPermission == LocationPermission.deniedForever) {
      _error =
          "Location permissions are permanently denied. Please enable them in settings.";
      notifyListeners();
      return false;
    }

    notifyListeners();
    return _locationPermission == LocationPermission.always ||
        _locationPermission == LocationPermission.whileInUse;
  }

  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }

  Future<void> loadPlaces() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final hasPermission = await checkAndRequestLocationPermission();
      if (!hasPermission) {
        return;
      }

      // Fetch live nearby places
      _nearbyPlaces = await _fetchLivePlaces();
      _popularPlaces = _nearbyPlaces.reversed.toList();
    } catch (e) {
      _error = "Failed to load places: ${e.toString()}";
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> searchPlaces(String query) async {
    if (query.isEmpty) {
      _searchResults = [];
      notifyListeners();
      return;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _searchResults = await googlePlacesRepository.searchPlaces(query);
    } catch (e) {
      _error = "Search failed: ${e.toString()}";
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<Place>> _fetchLivePlaces() async {
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        timeLimit: const Duration(seconds: 10),
      );
    } catch (e) {
      debugPrint("Failed to get current location: $e");
      position = await Geolocator.getLastKnownPosition();
    }

    if (position == null) {
      throw Exception(
        "Could not determine location. Ensure GPS is fully active.",
      );
    }

    // Get City Name
    String city = 'India'; // Default
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        city =
            placemarks.first.locality ??
            placemarks.first.administrativeArea ??
            'India';
      }
    } catch (e) {
      debugPrint('Geocoding error: $e');
    }

    // Try multiple queries to ensure results
    final queries = [
      "Tourist attractions in $city",
      "Mountains and forest and rivers and parks, $city",
      "Top rated places in $city",
    ];

    for (var query in queries) {
      try {
        final results = await googlePlacesRepository.searchPlaces(query);
        if (results.isNotEmpty) {
          return results;
        }
      } catch (e) {
        debugPrint('Error fetching for query "$query": $e');
      }
    }

    return [];
  }
}
