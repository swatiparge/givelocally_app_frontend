import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';
import '../services/geolocation_service.dart';

/// Result returned by the LocationPicker
class LocationResult {
  final LatLng location;
  final String? address;
  final String? area;
  // Structured manual-entry fields. Null when the result came from "Use Map"
  // rather than "Enter Manually" — callers should clear any previously
  // stored values in that case so stale manual details don't linger.
  final String? houseNo;
  final String? street;
  final String? landmark;

  const LocationResult({
    required this.location,
    this.address,
    this.area,
    this.houseNo,
    this.street,
    this.landmark,
  });
}

/// Configuration for LocationPicker appearance and behavior
class LocationPickerConfig {
  final String title;
  final String confirmButtonText;
  final bool showBackButton;
  final bool showManualSearch;
  final bool showPrivacyNotice;
  final bool showDetectedBadge;
  final String? privacyNoticeText;
  final double initialZoom;

  const LocationPickerConfig({
    this.title = 'Confirm Location',
    this.confirmButtonText = 'Confirm Location',
    this.showBackButton = true,
    this.showManualSearch = true,
    this.showPrivacyNotice = true,
    this.showDetectedBadge = true,
    this.privacyNoticeText,
    this.initialZoom = 15,
  });

  /// Config for onboarding flow
  static const LocationPickerConfig onboarding = LocationPickerConfig(
    title: 'Confirm Location',
    confirmButtonText: 'Confirm Location',
    showBackButton: true,
    showManualSearch: true,
    showPrivacyNotice: true,
    showDetectedBadge: true,
    initialZoom: 15,
  );

  /// Config for donation pickup location
  static const LocationPickerConfig donationPickup = LocationPickerConfig(
    title: 'Select Pickup Point',
    confirmButtonText: 'Confirm Location',
    showBackButton: true,
    showManualSearch: false,
    showPrivacyNotice: false,
    showDetectedBadge: false,
    initialZoom: 16,
  );
}

/// Widget for picking a location on the map.
/// Features a draggable pin that stays fixed while the map moves.
class LocationPicker extends StatefulWidget {
  /// Callback when user confirms the location.
  final ValueChanged<LocationResult> onLocationSelected;

  /// Initial camera position. If null, will try to use current location.
  final LatLng? initialPosition;

  /// Previously saved address/area for [initialPosition], if any. When
  /// provided, the picker shows these immediately instead of re-running
  /// reverse geocoding (which can resolve to a neighboring locality and
  /// overwrite what the user actually chose/typed last time).
  final String? initialAddress;
  final String? initialArea;
  final String? initialHouseNo;
  final String? initialStreet;
  final String? initialLandmark;

  /// Configuration for appearance and behavior.
  final LocationPickerConfig config;

  const LocationPicker({
    super.key,
    required this.onLocationSelected,
    this.initialPosition,
    this.initialAddress,
    this.initialArea,
    this.initialHouseNo,
    this.initialStreet,
    this.initialLandmark,
    this.config = LocationPickerConfig.onboarding,
  });

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  GoogleMapController? _mapController;
  LatLng? _currentCenter;
  String? _address;
  String? _area;
  bool _isLoadingAddress = false;
  bool _isDetected = false;
  Timer? _debounceTimer;
  Timer? _manualDebounceTimer;
  int _currentTab = 0; // 0 = Map, 1 = Manual
  final TextEditingController _houseNoController = TextEditingController();
  final TextEditingController _streetController = TextEditingController();
  final TextEditingController _landmarkController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentCenter = widget.initialPosition;
    _address = widget.initialAddress;
    _area = widget.initialArea;
    _houseNoController.text = widget.initialHouseNo ?? '';
    _streetController.text = widget.initialStreet ?? '';
    _landmarkController.text = widget.initialLandmark ?? '';
    _cityController.text = widget.initialArea ?? '';
    // If we already know the address for this exact position (e.g. editing
    // a previously saved location), default to whichever tab the user last
    // used and don't re-run reverse geocoding — that can resolve to a
    // neighboring locality and clobber what was actually saved.
    if (widget.initialHouseNo != null || widget.initialStreet != null) {
      _currentTab = 1;
    }
    _streetController.addListener(_onManualAddressChanged);
    _cityController.addListener(_onManualAddressChanged);
    _initializeLocation();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _manualDebounceTimer?.cancel();
    _streetController.removeListener(_onManualAddressChanged);
    _cityController.removeListener(_onManualAddressChanged);
    _houseNoController.dispose();
    _streetController.dispose();
    _landmarkController.dispose();
    _cityController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  /// Keeps the map's pin in sync while the user types on the "Enter
  /// Manually" tab, so switching back to "Use Map" reflects what they typed
  /// instead of showing the old/unrelated position.
  void _onManualAddressChanged() {
    if (_currentTab != 1) return;
    final street = _streetController.text.trim();
    final city = _cityController.text.trim();
    if (street.isEmpty && city.isEmpty) return;

    _manualDebounceTimer?.cancel();
    _manualDebounceTimer = Timer(const Duration(milliseconds: 600), () async {
      final query = [street, city].where((s) => s.isNotEmpty).join(", ");
      if (query.isEmpty || !mounted) return;
      try {
        final locations =
            await locationFromAddress(query).timeout(const Duration(seconds: 4));
        if (locations.isNotEmpty && mounted) {
          final target = LatLng(locations.first.latitude, locations.first.longitude);
          setState(() {
            _currentCenter = target;
            _address = query;
            if (city.isNotEmpty) _area = city;
          });
          _moveCameraTo(target);
        }
      } catch (e) {
        debugPrint("Manual address geocoding error: $e");
      }
    });
  }

  Future<void> _initializeLocation() async {
    if (_currentCenter == null) {
      final position = await GeolocationService.getCurrentPosition();
      if (position != null && mounted) {
        setState(() {
          _currentCenter = LatLng(position.latitude, position.longitude);
          _isDetected = true;
        });
        _moveCameraTo(_currentCenter!);
        _fetchAddress();
      } else if (mounted) {
        // GPS unavailable – fall back to a sensible default so the map shows.
        const fallback = LatLng(17.385044, 78.486671);
        setState(() {
          _currentCenter = fallback;
        });
        _moveCameraTo(fallback);
      }
    } else if (widget.initialAddress == null && widget.initialArea == null) {
      // Only reverse-geocode on open if we don't already know the address
      // for this position. Otherwise we'd silently overwrite the saved/typed
      // value with a (possibly different, e.g. neighboring-locality) result.
      _fetchAddress();
    }
  }

  void _moveCameraTo(LatLng target) {
    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: target, zoom: widget.config.initialZoom),
      ),
    );
  }

  void _onCameraMove(CameraPosition position) {
    // CRITICAL: Removed setState from here.
    // Calling setState 60 times per second during map dragging causes massive lag.
    // We update the local variable only; the interactive pin is centered via the Stack.
    _currentCenter = position.target;
    
    if (_isDetected) {
      _isDetected = false;
      // We only rebuild once when detection is lost to ensure UI state is synced.
      setState(() {});
    }
  }

  Future<void> _fetchAddress() async {
    if (_currentCenter == null || !mounted) return;

    setState(() => _isLoadingAddress = true);

    try {
      final placemarks = await placemarkFromCoordinates(
        _currentCenter!.latitude,
        _currentCenter!.longitude,
      ).timeout(const Duration(seconds: 4));

      if (placemarks.isNotEmpty && mounted) {
        final place = placemarks.first;
        
        // Exact location name logic (Landmark > SubLocality > Locality)
        final area = place.subLocality?.isNotEmpty == true
            ? place.subLocality!
            : (place.thoroughfare?.isNotEmpty == true 
                ? place.thoroughfare! 
                : (place.locality ?? "Selected Location"));
        
        final fullAddress = <String>[
          if (place.name != null && place.name != place.subLocality) place.name!,
          if (place.subLocality != null) place.subLocality!,
          if (place.locality != null) place.locality!,
          if (place.postalCode != null) place.postalCode!,
        ].where((e) => e.isNotEmpty).join(", ");

        setState(() {
          _area = area;
          _address = fullAddress;
          _isLoadingAddress = false;
          // Only sync to the text field if we are still on the map tab
          if (_currentTab == 0) {
            _cityController.text = area;
          }
        });
      }
    } catch (e) {
      debugPrint("Geocoding error: $e");
      if (mounted) {
        setState(() {
          _address = "Custom Location";
          _area = "Custom Area";
          _isLoadingAddress = false;
        });
      }
    }
  }

  Future<void> _confirmLocation() async {
    if (_currentTab == 1) {
      // Manual entry validation
      if (_houseNoController.text.trim().isEmpty ||
          _streetController.text.trim().isEmpty ||
          _cityController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter House No, Street/Area and City')),
        );
        return;
      }
      final parts = [
        _houseNoController.text.trim(),
        _streetController.text.trim(),
        if (_landmarkController.text.trim().isNotEmpty) _landmarkController.text.trim(),
        _cityController.text.trim(),
      ];
      final manualAddress = parts.join(", ");
      
      setState(() => _isLoadingAddress = true);
      
      LatLng finalLocation = _currentCenter ?? const LatLng(17.3850, 78.4867);
      
      try {
        final query = "${_streetController.text.trim()}, ${_cityController.text.trim()}";
        final locations = await locationFromAddress(query).timeout(const Duration(seconds: 4));
        if (locations.isNotEmpty) {
          finalLocation = LatLng(locations.first.latitude, locations.first.longitude);
        }
      } catch (e) {
        debugPrint("Manual geocoding error: $e");
      }
      
      if (!mounted) return;
      setState(() => _isLoadingAddress = false);

      widget.onLocationSelected(
        LocationResult(
          location: finalLocation,
          address: manualAddress,
          area: _cityController.text.trim(),
          houseNo: _houseNoController.text.trim(),
          street: _streetController.text.trim(),
          landmark: _landmarkController.text.trim().isEmpty
              ? null
              : _landmarkController.text.trim(),
        ),
      );
      return;
    }

    if (_currentCenter != null) {
      widget.onLocationSelected(
        LocationResult(
          location: _currentCenter!,
          address: _address,
          area: _area,
          // Picked via map, not manual entry — clear any previously saved
          // manual fields so they don't linger as stale data.
          houseNo: null,
          street: null,
          landmark: null,
        ),
      );
    }
  }



  @override
  Widget build(BuildContext context) {
    if (_currentCenter == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          _buildMap(),
          _buildCenterPin(),
          _buildTopBar(),
          _buildBottomSheet(),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return GoogleMap(
      onMapCreated: (controller) => _mapController = controller,
      initialCameraPosition: CameraPosition(
        target: _currentCenter!,
        zoom: widget.config.initialZoom,
      ),
      onCameraMove: _onCameraMove,
      onCameraIdle: () {
        _debounceTimer?.cancel();
        _debounceTimer =
            Timer(const Duration(milliseconds: 350), _fetchAddress);
      },
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      mapType: MapType.normal,
    );
  }

  Widget _buildCenterPin() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _isLoadingAddress ? "Locating..." : "Move map to adjust",
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
            const Icon(Icons.location_on, color: Colors.red, size: 50),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            if (widget.config.showBackButton)
              _circleBtn(Icons.arrow_back, () => Navigator.pop(context)),
            Expanded(
              child: Center(
                child: Text(
                  widget.config.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomSheet() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [
              BoxShadow(color: Colors.black12, blurRadius: 20, spreadRadius: 5),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTabSwitcher(),
                const SizedBox(height: 24),
                if (_currentTab == 0) _buildMapTab() else _buildManualEntryTab(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                FocusScope.of(context).unfocus();
                setState(() => _currentTab = 0);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _currentTab == 0 ? const Color(0xFF2E7D32) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.map_outlined, size: 18, color: _currentTab == 0 ? Colors.white : Colors.grey.shade700),
                    const SizedBox(width: 8),
                    Text(
                      "Use Map",
                      style: TextStyle(
                        color: _currentTab == 0 ? Colors.white : Colors.grey.shade700,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() {
                _currentTab = 1;
                // Prefill from whatever the map tab already resolved, so the
                // manual fields reflect the existing/current location instead
                // of starting blank.
                if (_cityController.text.isEmpty && _area != null) {
                  _cityController.text = _area!;
                }
                if (_streetController.text.isEmpty && _address != null) {
                  _streetController.text = _address!;
                }
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _currentTab == 1 ? const Color(0xFF2E7D32) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.edit_outlined, size: 18, color: _currentTab == 1 ? Colors.white : Colors.grey.shade700),
                    const SizedBox(width: 8),
                    Text(
                      "Enter Manually",
                      style: TextStyle(
                        color: _currentTab == 1 ? Colors.white : Colors.grey.shade700,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.green.shade50.withOpacity(0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E4640),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.location_on, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _area ?? 'Loading...',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _address ?? 'Move the map to set location',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.green.shade100,
                  foregroundColor: Colors.green.shade800,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Drag the map to change location')));
                },
                child: const Text("Change", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildPrivacyNotice(),
        const SizedBox(height: 24),
        _buildConfirmButton(),
      ],
    );
  }

  Widget _buildManualEntryTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Enter your complete address for accurate delivery and pickup.",
          style: TextStyle(color: Colors.grey.shade700, fontSize: 14),
        ),
        const SizedBox(height: 20),
        _buildInputField("FLAT / HOUSE NO.", _houseNoController, "e.g. B-204, Green Towers", Icons.home_outlined),
        const SizedBox(height: 16),
        _buildInputField("STREET / AREA", _streetController, "e.g. Navghar Road, Vasai East", Icons.location_city_outlined),
        const SizedBox(height: 16),
        _buildInputField("LANDMARK (OPTIONAL)", _landmarkController, "e.g. Near Jain Temple", Icons.account_balance_outlined),
        const SizedBox(height: 16),
        _buildInputField("CITY / AREA", _cityController, "e.g. Vasai East", Icons.location_on_outlined, readOnly: false),
        const SizedBox(height: 16),
        _buildPrivacyNotice(),
        const SizedBox(height: 24),
        _buildConfirmButton(),
      ],
    );
  }

  Widget _buildInputField(String label, TextEditingController controller, String hint, IconData icon, {bool readOnly = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.green.shade800),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: Colors.green.shade900,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.green.shade200, width: 1.5),
          ),
          child: TextField(
            controller: controller,
            readOnly: readOnly,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.grey.shade400),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              suffixIcon: label.contains("CITY") && controller.text.isNotEmpty 
                  ? Icon(Icons.check_circle_outline, color: Colors.green.shade700) 
                  : null,
            ),
            onChanged: (v) {
              if (label.contains("CITY")) setState(() {});
              if (label.contains("HOUSE") || label.contains("STREET")) setState(() {});
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPrivacyNotice() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1), // pale orange
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade100),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: Colors.orange.shade800, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(fontSize: 12, color: Colors.orange.shade900, height: 1.4),
                children: const [
                  TextSpan(text: "Privacy & Trust: ", style: TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: "Your exact address is never shown publicly — only an approximate zone is visible."),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmButton() {
    bool isEnabled = true;
    if (_currentTab == 1) {
      if (_houseNoController.text.trim().isEmpty ||
          _streetController.text.trim().isEmpty ||
          _cityController.text.trim().isEmpty) {
        isEnabled = false;
      }
    } else {
      isEnabled = !_isLoadingAddress && _currentCenter != null;
    }

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1E4640),
        disabledBackgroundColor: Colors.green.shade100,
        minimumSize: const Size(double.infinity, 56),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
        elevation: 0,
      ),
      onPressed: isEnabled ? _confirmLocation : null,
      child: _isLoadingAddress && _currentTab == 0
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.location_on_outlined, color: isEnabled ? Colors.white : Colors.green.shade300, size: 20),
                const SizedBox(width: 8),
                Text(
                  widget.config.confirmButtonText,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isEnabled ? Colors.white : Colors.green.shade300,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap) {
    return CircleAvatar(
      backgroundColor: Colors.white,
      child: IconButton(
        icon: Icon(icon, color: Colors.black),
        onPressed: onTap,
      ),
    );
  }
}
