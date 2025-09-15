    import 'package:latlong2/latlong.dart';
    
    class Place {
      final String name;
      final LatLng location;
      final String amenity; // Loại địa điểm (vd: restaurant, museum)
    
      Place({
        required this.name,
        required this.location,
        required this.amenity,
      });
    }
    

