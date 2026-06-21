import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_provider.dart';
import '../../services/storage_service.dart';
import '../../widgets/donation/location_picker_field.dart';
import '../../widgets/donation/photo_picker_field.dart';
import '../../widgets/donation/donation_success_view.dart';
import '../profile/my_donations_screen.dart';
import '../../services/geolocation_service.dart';

class ToysDonationScreen extends ConsumerStatefulWidget {
  const ToysDonationScreen({super.key});

  @override
  ConsumerState<ToysDonationScreen> createState() => _ToysDonationScreenState();
}

class _ToysDonationScreenState extends ConsumerState<ToysDonationScreen> {
  final _formKey = GlobalKey<FormState>();
  int _currentStep = 1;
  bool _isLoading = false;

  final StorageService _storageService = StorageService();

  // Step 1 fields
  String _toyType = 'other';
  String? _ageGroup;
  int _quantity = 1;
  String _condition = 'good';
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final List<File> _images = [];

  // Step 2: Location
  String _selectedAddress = '';
  double _lat = 0.0;
  double _lng = 0.0;

  late final TextEditingController _addressController;
  Timer? _addressDebounce;
  bool _suppressAddressSync = false;

  static const _toyTypes = ['board_games', 'outdoor', 'educational', 'soft_toys', 'other'];
  static const _ageGroups = ['0-2', '3-5', '6-10', '10+'];
  static const _conditions = ['new', 'good', 'fair'];

  static String _toyLabel(String t) {
    switch (t) {
      case 'board_games': return 'Board Games';
      case 'outdoor': return 'Outdoor';
      case 'educational': return 'Educational';
      case 'soft_toys': return 'Soft Toys';
      default: return 'Other';
    }
  }

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(text: _selectedAddress);
    _addressController.addListener(_onAddressTextChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = ref.read(userModelProvider).value;
      if (user != null && user.latitude != null && user.longitude != null) {
        setState(() {
          _lat = user.latitude!;
          _lng = user.longitude!;
          final addr = user.address ?? user.area ?? '';
          if (addr.isNotEmpty) {
            _selectedAddress = addr;
            _addressController.text = addr;
          }
        });
      } else {
        final pos = await GeolocationService.getCurrentPosition();
        if (pos != null && mounted) {
          setState(() {
            _lat = pos.latitude;
            _lng = pos.longitude;
          });
          try {
            final placemarks =
                await placemarkFromCoordinates(pos.latitude, pos.longitude);
            if (placemarks.isNotEmpty && mounted) {
              final p = placemarks.first;
              final addr =
                  "${p.name ?? ''}, ${p.subLocality ?? ''}, ${p.locality ?? ''}, ${p.postalCode ?? ''}";
              setState(() {
                _selectedAddress = addr;
                _addressController.text = addr;
              });
            }
          } catch (_) {}
        }
      }
    });
  }

  @override
  void dispose() {
    _addressDebounce?.cancel();
    _addressController.removeListener(_onAddressTextChanged);
    _addressController.dispose();
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _onAddressTextChanged() {
    if (_suppressAddressSync) return;
    final text = _addressController.text.trim();
    _selectedAddress = text;
    _addressDebounce?.cancel();
    if (text.length < 5) return;
    _addressDebounce = Timer(const Duration(milliseconds: 700), () async {
      try {
        final locations = await locationFromAddress(text);
        if (!mounted) return;
        if (_addressController.text.trim() != text) return;
        if (locations.isEmpty) return;
        setState(() {
          _lat = locations.first.latitude;
          _lng = locations.first.longitude;
        });
      } catch (_) {}
    });
  }

  void _nextStep() {
    if (_formKey.currentState!.validate()) {
      if (_images.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please add at least one photo")),
        );
        return;
      }
      setState(() => _currentStep = 2);
    }
  }

  Future<void> _submitDonation() async {
    if (_lat == 0.0 || _lng == 0.0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a pickup location")),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      final idToken = await user?.getIdToken();
      final userModel = ref.read(userModelProvider).value;
      final appCheckToken = await FirebaseAppCheck.instance.getToken();

      final List<String> imageUrls = [];
      final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
      for (final f in _images.take(3)) {
        final url = await _storageService.uploadImage(f, tempId);
        if (url.isNotEmpty) imageUrls.add(url);
      }
      if (imageUrls.isEmpty) throw Exception("Image upload failed");

      final title = _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : "${_toyLabel(_toyType)}${_ageGroup != null ? ' (Ages $_ageGroup)' : ''}";
      final description = _descController.text.trim().isNotEmpty
          ? _descController.text.trim()
          : "Donating $_quantity ${_toyLabel(_toyType).toLowerCase()}. ${_ageGroup != null ? 'Suitable for ages $_ageGroup. ' : ''}Condition: $_condition.";

      final now = DateTime.now();
      final payload = {
        "data": {
          "category": "toys_games",
          "toy_type": _toyType,
          if (_ageGroup != null) "age_group": _ageGroup,
          "toys_quantity": _quantity,
          "donor_name": userModel?.name ?? user?.displayName ?? "",
          "title": title,
          "description": description,
          "images": imageUrls,
          "condition": _condition,
          "location": {"_latitude": _lat, "_longitude": _lng},
          "address": _selectedAddress,
          "pickup_window": {
            "start_date": {
              "_seconds": now.millisecondsSinceEpoch ~/ 1000,
              "_nanoseconds": 0,
            },
            "end_date": {
              "_seconds":
                  now.add(const Duration(days: 30)).millisecondsSinceEpoch ~/
                  1000,
              "_nanoseconds": 0,
            },
          },
          "expiry_date": {
            "_seconds":
                now.add(const Duration(days: 30)).millisecondsSinceEpoch ~/
                1000,
            "_nanoseconds": 0,
          },
        },
      };

      final response = await http.post(
        Uri.parse("https://createdonation-u6nq5a5ajq-as.a.run.app"),
        headers: {
          "Content-Type": "application/json",
          "X-Firebase-AppCheck": appCheckToken ?? "",
          if (idToken != null) "Authorization": "Bearer $idToken",
        },
        body: jsonEncode(payload),
      );

      if (response.statusCode == 200) {
        if (mounted) _showSuccessDialog();
      } else {
        throw Exception(
          jsonDecode(response.body)['error']?['message'] ?? "Failed to post",
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text("Error: $e"), backgroundColor: Colors.redAccent),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DonationSuccessView(
          onPostAnother: () => context.go('/home'),
          onViewDonation: () {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const MyDonationsScreen()),
              (r) => r.isFirst,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => _currentStep == 2
              ? setState(() => _currentStep = 1)
              : Navigator.pop(context),
        ),
        title: const Text(
          "Donate Toys & Games",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              _buildProgress(),
              _currentStep == 1 ? _buildStep1() : _buildStep2(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgress() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 100, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: Colors.green,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: _currentStep == 2 ? Colors.green : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label("Toy / Game Type"),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _toyTypes
                .map((t) => GestureDetector(
                      onTap: () => setState(() => _toyType = t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: _toyType == t
                              ? Colors.green
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: _toyType == t
                                  ? Colors.green
                                  : Colors.grey.shade300),
                        ),
                        child: Text(
                          _toyLabel(t),
                          style: TextStyle(
                            color: _toyType == t ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          _label("Age Group (optional)"),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _ageGroups
                .map((a) => GestureDetector(
                      onTap: () =>
                          setState(() => _ageGroup = _ageGroup == a ? null : a),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: _ageGroup == a
                              ? Colors.orange.shade400
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: _ageGroup == a
                                  ? Colors.orange
                                  : Colors.grey.shade300),
                        ),
                        child: Text(
                          "Ages $a",
                          style: TextStyle(
                            color: _ageGroup == a
                                ? Colors.white
                                : Colors.black87,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          _label("Quantity"),
          Row(
            children: [
              IconButton(
                onPressed: () =>
                    setState(() => _quantity = (_quantity - 1).clamp(1, 50)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text("$_quantity",
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              IconButton(
                onPressed: () =>
                    setState(() => _quantity = (_quantity + 1).clamp(1, 50)),
                icon:
                    const Icon(Icons.add_circle_outline, color: Colors.green),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _label("Condition"),
          Row(
            children: _conditions
                .map((c) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _chipOption(
                          "${c[0].toUpperCase()}${c.substring(1)}",
                          _condition == c,
                          () => setState(() => _condition = c),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          _label("Title (optional)"),
          TextFormField(
            controller: _titleController,
            decoration: _inputDeco("e.g. Lego Set, Scrabble, Cricket Bat"),
            maxLength: 100,
          ),
          const SizedBox(height: 12),
          _label("Description (optional)"),
          TextFormField(
            controller: _descController,
            decoration: _inputDeco("Any details about the toy or game..."),
            maxLines: 3,
            maxLength: 500,
          ),
          const SizedBox(height: 20),
          DonationPhotoPicker(
            images: _images,
            onAdd: () async {
              if (_images.length >= 5) return;
              final picker = ImagePicker();
              final photo = await picker.pickImage(
                source: ImageSource.camera,
                imageQuality: 70,
                maxWidth: 1024,
              );
              if (photo != null) setState(() => _images.add(File(photo.path)));
            },
            onRemove: (i) => setState(() => _images.removeAt(i)),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _nextStep,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text("Next: Set Location",
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocationPickerField(
            selectedLocation: (_lat != 0.0 && _lng != 0.0) ? LatLng(_lat, _lng) : null,
            address: _selectedAddress,
            onLocationSelected: (loc, addr) {
              _suppressAddressSync = true;
              setState(() {
                _lat = loc.latitude;
                _lng = loc.longitude;
                _selectedAddress = addr;
                _addressController.text = addr;
              });
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _suppressAddressSync = false,
              );
            },
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _submitDonation,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 3))
                  : const Text("Post Donation",
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      );

  InputDecoration _inputDeco(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Colors.grey.shade50,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.green, width: 1.5)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      );

  Widget _chipOption(String label, bool selected, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? Colors.green : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: selected ? Colors.green : Colors.grey.shade300),
          ),
          child: Center(
            child: Text(label,
                style: TextStyle(
                    color: selected ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
          ),
        ),
      );
}
