import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:developer' as developer;

import '../api/weather_api_service.dart';
import '../models/place.dart';
import '../models/weather.dart';
import '../widgets/explore_tab_widget.dart';
import '../widgets/weather_info_widget.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final String _orsApiKey = "eyJvcmciOiI1YjNjZTM1OTc4NTExMTAwMDFjZjYyNDgiLCJpZCI6ImMzMDMwNmFmMDIxODQyYjQ5MTk3ODVhNWEzZTIyOWViIiwiaCI6Im11cm11cjY0In0=";
  final String _owmApiKey = "dd09e72e3161ab5c27bd4c67a0938fef";

  late final WeatherApiService _weatherApiService;
  late final Future<LatLng> _initialPositionFuture;
  final MapController _mapController = MapController();
  
  LatLng? _liveGpsPosition; 
  LatLng? _manualStartPosition;
  
  List<LatLng> _routePoints = [];
  Marker? _destinationMarker;
  
  Map<String, dynamic>? _routeGeometry; 
  List<Place> _poisAlongRoute = [];     
  bool _isFindingPois = false;         

  int _selectedIndex = 0;

  final TextEditingController _startController = TextEditingController();
  final TextEditingController _destinationController = TextEditingController();
  final FocusNode _startFocusNode = FocusNode();
  final FocusNode _destinationFocusNode = FocusNode();
  
  List<Map<String, dynamic>> _startSearchSuggestions = [];
  List<Map<String, dynamic>> _destinationSearchSuggestions = [];
  Timer? _debounce;
  StreamSubscription<Position>? _positionStreamSubscription;

  String _selectedTravelMode = 'driving-car';
  double? _routeDuration;
  double? _routeDistance;
  
  List<Forecast> _routeForecasts = [];
  bool _isFetchingWeather = false;

  // --- BIẾN MỚI CHO TÍNH NĂNG MÔ PHỎNG ---
  bool _isPlacingAccident = false;
  bool _isRaining = false;
  final List<Marker> _accidentMarkers = [];
  final List<LatLng> _accidentPoints = [];
  // -----------------------------------------
  
  @override
  void initState() {
    super.initState();
    _weatherApiService = WeatherApiService(apiKey: _owmApiKey);
    _initialPositionFuture = _getInitialLocation();
    _listenToGpsChanges();
  }

  @override
  void dispose() {
    _positionStreamSubscription?.cancel();
    _debounce?.cancel();
    _startController.dispose();
    _destinationController.dispose();
    _startFocusNode.dispose();
    _destinationFocusNode.dispose();
    super.dispose();
  }
  
  void _listenToGpsChanges() {
    _positionStreamSubscription = Geolocator.getPositionStream().listen(
      (Position position) {
        if (mounted) {
          final newGpsPosition = LatLng(position.latitude, position.longitude);
          if (_manualStartPosition == null) {
            setState(() {
              _liveGpsPosition = newGpsPosition;
              _startController.text = 'Vị trí hiện tại của bạn';
            });
          } else {
            _liveGpsPosition = newGpsPosition;
          }
        }
      },
      onError: (error) {
        if (error is LocationServiceDisabledException) {
          if (mounted) {
            setState(() {
              _liveGpsPosition = null;
              if (_manualStartPosition == null) _startController.text = '';
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('GPS đã bị tắt.')),
            );
          }
        }
      }
    );
  }

  Future<LatLng> _getInitialLocation() async { 
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      final defaultLocation = const LatLng(10.7769, 106.7009);
      setState(() {
         _manualStartPosition = defaultLocation;
         _startController.text = 'Thành phố Hồ Chí Minh';
      });
      return defaultLocation;
    }
    
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        final defaultLocation = const LatLng(10.7769, 106.7009);
        setState(() {
           _manualStartPosition = defaultLocation;
           _startController.text = 'Thành phố Hồ Chí Minh';
        });
        return defaultLocation;
      }
    }
    
    Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    final currentLocation = LatLng(position.latitude, position.longitude);
    setState(() {
      _liveGpsPosition = currentLocation;
      _startController.text = 'Vị trí hiện tại của bạn';
    }); 
    return currentLocation;
  }
  
  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  // --- WIDGET BUILDERS ---

  Widget _buildBody() {
    LatLng initialCenter = _liveGpsPosition ?? _manualStartPosition ?? const LatLng(10.7769, 106.7009);
    final isRouteTooLong = (_routeDistance ?? 0) > 1000000;

    switch (_selectedIndex) {
      case 0: return _buildMap(initialCenter);
      case 1:
        return ExploreTabWidget(
          hasRoute: _routeGeometry != null,
          isRouteTooLong: isRouteTooLong,
          pois: _poisAlongRoute,
          isLoading: _isFindingPois,
          onFindPois: _findPoisAlongRoute,
          onFindNearbyPois: _findNearbyPois,
          onPoiSelected: (place) {
            setState(() => _selectedIndex = 0);
            Future.delayed(const Duration(milliseconds: 100), () {
              if (mounted) _mapController.move(place.location, 16.0);
            });
          },
        );
      case 2:
        return WeatherInfoWidget(
          routeForecasts: _routeForecasts,
          isLoading: _isFetchingWeather,
        );
      default:
        return _buildMap(initialCenter);
    }
  }

  Widget _buildMap(LatLng initialCenter) {
    return GestureDetector(
      onTap: () {
        _startFocusNode.unfocus();
        _destinationFocusNode.unfocus();
      },
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: 15.0,
              onTap: (tapPosition, point) => _handleMapTap(point),
              onLongPress: (tapPosition, point) => _handleMapTap(point),
            ),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.smartmap_app'),
              PolylineLayer(polylines: [Polyline(points: _routePoints, color: Colors.blueAccent, strokeWidth: 5)]),
              MarkerLayer(
                markers: [
                  if (_liveGpsPosition != null)
                    Marker(point: _liveGpsPosition!, child: const Icon(Icons.my_location, color: Colors.blue, size: 30)),
                  
                  if (_manualStartPosition != null)
                    Marker(
                      point: _manualStartPosition!, 
                      child: Tooltip(
                        message: "Điểm bắt đầu",
                        child: Icon(Icons.location_on, color: Colors.orange[800], size: 30)
                      )
                    ),

                  if (_destinationMarker != null) _destinationMarker!,
                  ..._accidentMarkers,
                ],
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: _buildSearchUI(),
            ),
          ),
          _buildRouteInfoPanel(),
        ],
      ),
    );
  }

  Widget _buildSearchUI() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSearchBox(
                controller: _startController,
                focusNode: _startFocusNode,
                hintText: 'Điểm bắt đầu...',
                icon: Icons.trip_origin,
                onChanged: (query) => _getSearchSuggestions(query, isStart: true),
                suffixIcon: IconButton(
                  icon: Icon(_manualStartPosition != null ? Icons.close_rounded : Icons.my_location),
                  color: Colors.grey,
                  onPressed: _resetStartLocationToGps,
                ),
                isTop: true,
              ),
              const Divider(height: 1),
              _buildSearchBox(
                controller: _destinationController,
                focusNode: _destinationFocusNode,
                hintText: 'Tìm kiếm điểm đến...',
                icon: Icons.search,
                onChanged: (query) => _getSearchSuggestions(query, isStart: false),
                isBottom: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        if (_startFocusNode.hasFocus && _startSearchSuggestions.isNotEmpty)
          _buildSuggestionList(_startSearchSuggestions, isStart: true),
          
        if (_destinationFocusNode.hasFocus && _destinationSearchSuggestions.isNotEmpty)
          _buildSuggestionList(_destinationSearchSuggestions, isStart: false),
      ],
    );
  }
  
  Widget _buildSearchBox({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hintText,
    required IconData icon,
    required ValueChanged<String> onChanged,
    Widget? suffixIcon,
    bool isTop = false,
    bool isBottom = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isTop && isBottom ? BorderRadius.circular(30)
          : isTop ? const BorderRadius.vertical(top: Radius.circular(30))
          : isBottom ? const BorderRadius.vertical(bottom: Radius.circular(30))
          : null,
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Icon(icon, color: Colors.grey.shade600),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              decoration: InputDecoration(
                hintText: hintText,
                border: InputBorder.none,
              ),
              onChanged: onChanged,
            )
          ),
          if (suffixIcon != null) suffixIcon,
        ],
      ),
    );
  }
  
  Widget _buildSuggestionList(List<Map<String, dynamic>> suggestions, {required bool isStart}) {
    return Material(
      elevation: 4.0,
      borderRadius: BorderRadius.circular(16),
      child: ListView.separated(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        itemCount: suggestions.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final suggestion = suggestions[index];
          return ListTile(
            title: Text(suggestion['name']),
            onTap: () {
              final coords = suggestion['geometry']['coordinates'];
              final point = LatLng(coords[1], coords[0]);
              final name = suggestion['name'];

              if (isStart) {
                setState(() {
                  _manualStartPosition = point;
                  _startController.text = name;
                  _startFocusNode.unfocus();
                  _startSearchSuggestions.clear();
                });
                if (_destinationMarker != null) {
                  _getRoute();
                }
              } else {
                _destinationController.text = name;
                _destinationFocusNode.unfocus();
                _destinationSearchSuggestions.clear();
                // ***** SỬA LỖI: Gọi _handleMapTap để đặt marker VÀ tìm đường *****
                _handleMapTap(point, placeName: name);
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildRouteInfoPanel() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      bottom: (_routePoints.isNotEmpty) ? 0 : -300,
      left: 0,
      right: 0,
      child: Card(
        margin: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      if (_isRaining)
                        Padding(
                          padding: const EdgeInsets.only(right: 8.0),
                          child: Icon(Icons.water_drop, color: Colors.blue.shade300, size: 24),
                        ),
                      Text(
                        _getTravelModeName(),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _clearRoute,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildTravelModeIcon(Icons.directions_car, 'driving-car', 'Ô tô'),
                  _buildTravelModeIcon(Icons.two_wheeler, 'cycling-road', 'Xe máy'),
                  _buildTravelModeIcon(Icons.directions_walk, 'foot-walking', 'Đi bộ'),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                   Text(
                    _formatDuration(_routeDuration ?? 0),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).primaryColor,
                        ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '(${_formatDistance(_routeDistance ?? 0)})',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ],
              ),
              if (_isRaining) ...[
                const SizedBox(height: 8),
                Text(
                  'Ước tính khi trời mưa',
                  style: TextStyle(color: Colors.blue.shade700, fontStyle: FontStyle.italic),
                ),
              ]
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTravelModeIcon(IconData icon, String mode, String tooltip) {
    final isSelected = _selectedTravelMode == mode;
    return Column(
      children: [
        IconButton(
          icon: Icon(icon, color: isSelected ? Theme.of(context).primaryColor : Colors.grey.shade600, size: 28),
          tooltip: tooltip,
          onPressed: () {
            setState(() { _selectedTravelMode = mode; });
            _getRoute();
          },
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: isSelected ? 24 : 0,
          height: 3,
          decoration: BoxDecoration(
            color: Theme.of(context).primaryColor,
            borderRadius: BorderRadius.circular(2)
          ),
        )
      ],
    );
  }
  
  Widget _buildSimulationControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton(
          heroTag: "center_location_fab",
          onPressed: _centerOnCurrentLocation,
          backgroundColor: Colors.white,
          child: const Icon(Icons.my_location),
        ),
        const SizedBox(height: 16),
        if (_routePoints.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: 'rain_sim',
                tooltip: 'Mô phỏng trời mưa',
                onPressed: _toggleRainSimulation,
                backgroundColor: _isRaining ? Theme.of(context).primaryColor : Colors.white,
                child: Icon(
                  Icons.water_drop_outlined,
                  color: _isRaining ? Colors.white : Theme.of(context).primaryColor,
                ),
              ),
              const SizedBox(width: 8),
              FloatingActionButton.small(
                heroTag: 'accident_sim',
                tooltip: 'Mô phỏng tai nạn',
                onPressed: _startPlacingAccident,
                backgroundColor: _isPlacingAccident ? Theme.of(context).colorScheme.error : Colors.white,
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: _isPlacingAccident ? Colors.white : Theme.of(context).colorScheme.error,
                ),
              ),
              if (_accidentPoints.isNotEmpty) ...[
                const SizedBox(width: 8),
                FloatingActionButton.small(
                  heroTag: 'clear_accidents_sim',
                  tooltip: 'Xóa các điểm tai nạn',
                  onPressed: _clearAccidents,
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.delete_sweep_outlined,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ]
            ],
          ),
      ],
    );
  }
  
  // --- LOGIC METHODS ---
  Future<void> _handleMapTap(LatLng point, {String? placeName}) async {
    if (_isPlacingAccident) {
      _addAccidentAt(point);
      return;
    }
    
    setState(() {
      _destinationMarker = Marker(
        point: point,
        child: Tooltip(
          message: placeName ?? 'Điểm đến',
          child: Icon(Icons.location_pin, color: Colors.red.shade700, size: 40)
        ),
      );
    });
    await _getRoute();
  }

  void _getSearchSuggestions(String query, {required bool isStart}) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      final suggestionsList = isStart ? _startSearchSuggestions : _destinationSearchSuggestions;
      if (query.length < 3) {
        setState(() => suggestionsList.clear());
        return;
      }
      final currentPos = _manualStartPosition ?? _liveGpsPosition;
      String focusParam = currentPos != null ? '&focus.point.lon=${currentPos.longitude}&focus.point.lat=${currentPos.latitude}' : '';
      final url = 'https://api.openrouteservice.org/geocode/autocomplete?api_key=$_orsApiKey&text=$query&boundary.country=VN$focusParam';
      try {
        final response = await http.get(Uri.parse(url));
        if (mounted && response.statusCode == 200) {
          final data = json.decode(response.body);
          setState(() {
            suggestionsList.clear();
            suggestionsList.addAll((data['features'] as List)
                .map((feature) => {
                      'name': feature['properties']['label'],
                      'geometry': feature['geometry'],
                    })
                .toList());
          });
        }
      } catch (e) {
        developer.log("Lỗi autocomplete: $e", name: "MapScreen");
      }
    });
  }
  
  Future<void> _getRoute() async {
    if (_destinationMarker == null) return;
    final start = _manualStartPosition ?? _liveGpsPosition;
    if (start == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng chọn điểm bắt đầu.')));
      return;
    }
    
    final end = _destinationMarker!.point;
    
    Map<String, dynamic>? avoidPolygons;
    if (_accidentPoints.isNotEmpty) {
      final polygons = _accidentPoints.map((p) {
        const buffer = 0.001;
        return [
          [p.longitude - buffer, p.latitude - buffer],
          [p.longitude + buffer, p.latitude - buffer],
          [p.longitude + buffer, p.latitude + buffer],
          [p.longitude - buffer, p.latitude + buffer],
          [p.longitude - buffer, p.latitude - buffer],
        ];
      }).toList();
      avoidPolygons = { "type": "MultiPolygon", "coordinates": [polygons] };
    }

    final Map<String, dynamic> requestBody = {
      "coordinates": [
        [start.longitude, start.latitude],
        [end.longitude, end.latitude]
      ],
      if(avoidPolygons != null)
      "options": {
        "avoid_polygons": avoidPolygons
      }
    };
    
    final url = 'https://api.openrouteservice.org/v2/directions/$_selectedTravelMode/geojson';
    
    try {
      final response = await http.post(
        Uri.parse(url), 
        headers: {
          'Authorization': _orsApiKey,
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: json.encode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final coordinates = data['features'][0]['geometry']['coordinates'];
        final points = coordinates.map<LatLng>((coord) => LatLng(coord[1], coord[0])).toList();
        final summary = data['features'][0]['properties']['summary'];
        
        double duration = (summary['duration'] as num).toDouble();
        if (_isRaining) {
          duration *= 1.2;
        }

        setState(() {
          _routePoints = points;
          _routeGeometry = data['features'][0]['geometry'];
          _routeDuration = duration;
          _routeDistance = (summary['distance'] as num).toDouble();
          _poisAlongRoute.clear();
          _routeForecasts.clear();
        });
        
        List<LatLng> intermediatePoints = [];
        if ((_routeDistance ?? 0) > 150000 && points.length > 2) { 
            intermediatePoints.add(points[(points.length ~/ 3)]);
            intermediatePoints.add(points[(points.length * 2) ~/ 3]);
        }
        await _updateWeatherForRoute(start, end, destinationName: _destinationController.text, intermediatePoints: intermediatePoints);

      } else {
        developer.log("Lỗi tìm đường từ ORS: ${response.body}", name: "MapScreen");
        final errorData = json.decode(response.body);
        String errorMessage = 'Không thể tìm thấy đường đi cho phương tiện này.';
        if (errorData['error']?['code'] == 2099) {
          errorMessage = 'Không thể tìm đường tránh. Vui lòng thử đặt điểm tai nạn ở vị trí khác.';
        }
        if(mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.orange.shade800,
            ));
        }
      }
    } catch (e) {
       developer.log("Lỗi tìm đường: $e", name: "MapScreen");
    }
  }

  void _clearRoute() {
    setState(() {
      _routePoints.clear();
      _destinationMarker = null;
      _routeGeometry = null;
      _routeDuration = null;
      _routeDistance = null;
      _poisAlongRoute.clear();
      _destinationController.clear();
      _routeForecasts.clear();
      _accidentMarkers.clear();
      _accidentPoints.clear();
    });
  }
  
  Future<void> _updateWeatherForRoute(LatLng start, LatLng end, {String? destinationName, List<LatLng>? intermediatePoints}) async {
    setState(() => _isFetchingWeather = true);
    try {
      final pointsToFetch = [start, ...?intermediatePoints, end];
      final fetchedForecasts = await Future.wait(
        pointsToFetch.map((point) => _weatherApiService.fetchForecast(point))
      );
      final uniqueForecasts = <Forecast>[];
      final seenLocations = <String>{};

      for (int i = 0; i < fetchedForecasts.length; i++) {
        String bestName = fetchedForecasts[i].locationName;
        final point = pointsToFetch[i];

        final reverseGeocodedName = await _getCityNameFromLatLng(point);
        if (reverseGeocodedName != 'Địa điểm không xác định') {
            bestName = reverseGeocodedName;
        }

        if (i == 0) {
            if (_startController.text != 'Vị trí hiện tại của bạn' && _startController.text.isNotEmpty) {
                bestName = _startController.text;
            }
        } else if (i == fetchedForecasts.length - 1) {
            if (destinationName != null && destinationName.isNotEmpty) {
                bestName = destinationName;
            }
        }

        if (seenLocations.add(bestName.toLowerCase().split(',').first)) {
          uniqueForecasts.add(Forecast(
            locationName: bestName,
            hourlyForecast: fetchedForecasts[i].hourlyForecast,
          ));
        }
      }

      if (mounted) {
        setState(() { _routeForecasts = uniqueForecasts; });
      }
    } catch (e) {
      developer.log('Failed to fetch route weather: $e', name: "MapScreen");
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể tải dự báo thời tiết.')));
      }
    } finally {
       if (mounted) setState(() => _isFetchingWeather = false);
    }
  }

  Future<String> _getCityNameFromLatLng(LatLng point) async {
    final url = 'https://api.openrouteservice.org/geocode/reverse?api_key=$_orsApiKey&point.lon=${point.longitude}&point.lat=${point.latitude}&layers=locality,region&sources=osm';
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if ((data['features'] as List).isNotEmpty) {
          final properties = data['features'][0]['properties'];
          return properties['locality'] ?? properties['region'] ?? 'Địa điểm không xác định';
        }
      }
      return 'Địa điểm không xác định';
    } catch (e) {
      developer.log("Lỗi dịch ngược tọa độ: $e", name: "MapScreen");
      return 'Địa điểm không xác định';
    }
  }

  Future<void> _findPoisAlongRoute() async {
    if ((_routeDistance ?? 0) > 1000000) {
      return;
    }
    if (_routeGeometry == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng tạo một tuyến đường trước.')));
      return;
    }
    final originalCoordinates = _routeGeometry!['coordinates'] as List;
    final cleanCoordinates = originalCoordinates.map((coord) => [coord[0], coord[1]]).toList();
    final payload = {
      'request': 'pois',
      'geometry': { 'geojson': { 'type': 'LineString', 'coordinates': cleanCoordinates }, 'buffer': 2000, },
      'limit': 50,
      'filters': { 'category_group_ids': [130, 580, 420, 260, 220] }
    };
    await _performPoiSearch(payload);
  }

  Future<void> _findNearbyPois() async {
    final searchCenter = _manualStartPosition ?? _liveGpsPosition;
    if (searchCenter == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể xác định vị trí để tìm kiếm.')));
      return;
    }
    final payload = {
      'request': 'pois',
      'geometry': { 'geojson': { 'type': 'Point', 'coordinates': [searchCenter.longitude, searchCenter.latitude] }, 'buffer': 2000, },
      'limit': 50,
      'filters': { 'category_group_ids': [130, 580, 420, 260, 220] }
    };
    await _performPoiSearch(payload);
  }
  
  Future<void> _performPoiSearch(Map<String, dynamic> payload) async {
    setState(() => _isFindingPois = true);
    const url = 'https://api.openrouteservice.org/pois';
    try {
      final response = await http.post( Uri.parse(url), headers: { 'Authorization': _orsApiKey, 'Content-Type': 'application/json; charset=utf-8'  }, body: json.encode(payload) );
      if (mounted && response.statusCode == 200) {
        final data = json.decode(response.body);
        final features = data['features'] as List;
        final places = <Place>[];
        for (var feature in features) {
          final properties = feature['properties'];
          final name = properties['osm_tags']?['name'];
          if (name == null || name.isEmpty) { continue;  }
          final amenity = properties['category_name'] ?? '';
          final coords = feature['geometry']['coordinates'];
          places.add(Place(name: name, location: LatLng(coords[1], coords[0]), amenity: amenity));
        }
        setState(() {
          _poisAlongRoute = places;
          if(places.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không tìm thấy địa điểm nào phù hợp.')));
          }
        });
      } else if (mounted) {
        developer.log('Lỗi từ ORS POI API: ${response.body}', name: "MapScreen");
        String errorMessage = 'Không tìm thấy địa điểm nào.';
        if (response.statusCode >= 500) {
          errorMessage = 'Dịch vụ tìm địa điểm đang gặp sự cố. Vui lòng thử lại sau.';
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    } catch (e) {
      developer.log('Lỗi khi tìm POI: $e', name: "MapScreen");
    } finally {
      if (mounted) setState(() => _isFindingPois = false);
    }
  }
  
  void _centerOnCurrentLocation() { 
    final currentPos = _manualStartPosition ?? _liveGpsPosition;
    if (currentPos != null) { 
      _mapController.move(currentPos, 15.0); 
    } 
  }

  void _resetStartLocationToGps() {
    _startFocusNode.unfocus();
    setState(() {
      _manualStartPosition = null; 
      _startController.text = _liveGpsPosition != null ? 'Vị trí hiện tại của bạn' : '';
      _startSearchSuggestions.clear();
    });
    if (_destinationMarker != null) {
      _getRoute();
    }
  }

  void _toggleRainSimulation() {
    setState(() {
      _isRaining = !_isRaining;
    });
    if (_routePoints.isNotEmpty) {
      _getRoute();
    }
  }
  
  void _startPlacingAccident() {
    if (_routePoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng tạo một tuyến đường trước khi mô phỏng tai nạn.')),
      );
      return;
    }
    if ((_routeDistance ?? 0) > 150000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mô phỏng tai nạn chỉ hoạt động với tuyến đường dưới 150km.')),
      );
      return;
    }
    setState(() {
      _isPlacingAccident = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Chạm vào bản đồ để đặt vị trí tai nạn.')),
    );
  }

  void _addAccidentAt(LatLng point) {
    setState(() {
      _accidentPoints.add(point);
      _accidentMarkers.add(
        Marker(
          point: point,
          width: 80,
          height: 80,
          child: const Icon(Icons.warning, color: Colors.red, size: 40),
        )
      );
      _isPlacingAccident = false;
    });
    _getRoute();
  }

  void _clearAccidents() {
    setState(() {
      _accidentMarkers.clear();
      _accidentPoints.clear();
    });
    if (_routePoints.isNotEmpty) {
      _getRoute();
    }
  }

  // --- HELPER METHODS ---
  String _formatDuration(double seconds) {
    final duration = Duration(seconds: seconds.round());
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0) {
      return '$hours giờ $minutes phút';
    } else {
      return '$minutes phút';
    }
  }

  String _formatDistance(double meters) {
    final km = meters / 1000;
    return '${km.toStringAsFixed(1)} km';
  }

  String _getTravelModeName() {
    switch (_selectedTravelMode) {
      case 'driving-car': return 'Xe ô tô';
      case 'cycling-road': return 'Xe mô tô hai bánh';
      case 'foot-walking': return 'Đi bộ';
      default: return 'Chỉ đường';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: null,
      body: FutureBuilder<LatLng>(
        future: _initialPositionFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return const Center(child: Text('Không thể tải dữ liệu ban đầu.'));
          }
          return _buildBody();
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.map_outlined), activeIcon: Icon(Icons.map), label: 'Bản đồ'),
          BottomNavigationBarItem(icon: Icon(Icons.explore_outlined), activeIcon: Icon(Icons.explore), label: 'Khám phá'),
          BottomNavigationBarItem(icon: Icon(Icons.wb_sunny_outlined), activeIcon: Icon(Icons.wb_sunny), label: 'Thời tiết'),
        ],
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
      ),
      floatingActionButton: _selectedIndex == 0 
        ? Padding(
          padding: EdgeInsets.only(bottom: _routePoints.isNotEmpty ? 190 : 0),
          child: _buildSimulationControls(),
        )
        : null,
    );
  }
}

