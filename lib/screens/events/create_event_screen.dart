import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../widgets/donation/location_picker_field.dart';
import 'dart:io';

// Ensure your app has access to whatever location picker or image uploader it uses
// For now, we will handle UI bindings and stub the deeper upload logic 
import '../../services/api_service.dart';
import '../../providers/events_provider.dart';
import '../../services/storage_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../providers/auth_provider.dart';

class CreateEventScreen extends ConsumerStatefulWidget {
  const CreateEventScreen({super.key});

  @override
  ConsumerState<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends ConsumerState<CreateEventScreen> {
  final _formKey = GlobalKey<FormState>();
  
  File? _coverImage;
  String? _uploadedImageUrl;
  
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  
  String _selectedCategory = 'cleanup';
  final List<String> _categories = ['cleanup', 'upcycling', 'workshop', 'drive', 'other'];
  
  DateTime? _startsAt;
  
  String? _locationName;
  String? _locationAddress;
  double? _latitude;
  double? _longitude;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(userModelProvider).value;
      if (user != null) {
        setState(() {
          if (user.latitude != null && user.longitude != null) {
            _latitude = user.latitude!;
            _longitude = user.longitude!;
          }
          if (user.address != null && user.address!.isNotEmpty) {
            _locationAddress = user.address!;
            _locationName = user.address!.split(',').first;
          } else if (user.area != null && user.area!.isNotEmpty) {
            _locationAddress = user.area!;
            _locationName = user.area!;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _pickImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        _coverImage = File(image.path);
      });
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null) return;
    
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null) return;

    setState(() {
      _startsAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startsAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select an event date & time.')));
      return;
    }
    // Ensure location is selected
    if (_latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select an event location.')));
      return;
    }

    // Auto-generate end time as start + 2 hours
    final endAt = _startsAt!.add(const Duration(hours: 2));

    setState(() => _isLoading = true);

    try {
      // 1. Upload Cover Image
      if (_coverImage != null) {
         final storageService = StorageService();
         _uploadedImageUrl = await storageService.uploadImage(_coverImage!, 'event_${DateTime.now().millisecondsSinceEpoch}');
      }

      // 2. Call Cloud Function
      final eventId = await ApiService().createEvent(
        category: _selectedCategory,
        title: _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        startAt: _startsAt!,
        endAt: endAt,
        locationName: _locationName!,
        locationAddress: _locationAddress!,
        latitude: _latitude!,
        longitude: _longitude!,
        requireRsvp: true,
        rsvpFee: 9.0,
        coverImageUrl: _uploadedImageUrl,
      );

      if (eventId != null) {
        debugPrint('CREATE_EVENT: SUCCESS! eventId=$eventId');
        // Manual override: Force the image into Firestore manually 
        // in case the backend stripped it!
        if (_uploadedImageUrl != null) {
          try {
            await FirebaseFirestore.instance.collection('events').doc(eventId).update({
              'cover_image_url': _uploadedImageUrl,
              'coverImageUrl': _uploadedImageUrl,
              'images': [_uploadedImageUrl]
            });
            debugPrint('CREATE_EVENT: Manually updated events collection image');
          } catch(e) {
             debugPrint('CREATE_EVENT: events collection update failed (maybe wrong collection name) $e');
          }
          try {
            await FirebaseFirestore.instance.collection('donations').doc(eventId).update({
              'cover_image_url': _uploadedImageUrl,
              'coverImageUrl': _uploadedImageUrl,
              'images': [_uploadedImageUrl]
            });
            debugPrint('CREATE_EVENT: Manually updated donations collection image');
          } catch(e) { }
        }
        
        try {
          final verifyResult = await ApiService().getEventById(
            eventId: eventId,
            latitude: _latitude!,
            longitude: _longitude!,
          );
          debugPrint('CREATE_EVENT: VERIFY getEventById result: $verifyResult');
        } catch (verifyErr) {
          debugPrint('CREATE_EVENT: VERIFY getEventById ERROR: $verifyErr');
        }
        
        if (mounted) {
          ref.read(eventsFeedProvider.notifier).loadEvents(isRefresh: true);
          context.pop();
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Event Published Successfully!')));
        }
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Server returned empty event ID. Check backend logs.')));
      }
    } catch (e) {
      debugPrint('CREATE_EVENT_SCREEN: ERROR: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e', maxLines: 4, overflow: TextOverflow.ellipsis),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text('Create New Event', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 18)),
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => context.pop()),
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator())
        : Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Cover Image
                GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    height: 160,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.5), width: 1.5, style: BorderStyle.none),
                    ),
                    child: Stack(
                      children: [
                        // Hacky dashed border using a wrapping container (could use DottedBorder plugin)
                        // This approximates the UI
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            // Here a dotted border plugin is typically used, using a soft green tint border for now
                            border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.3), width: 2),
                          ),
                        ),
                        if (_coverImage != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.file(_coverImage!, width: double.infinity, height: double.infinity, fit: BoxFit.cover),
                          )
                        else
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: const Color(0xFF22C55E).withOpacity(0.1), shape: BoxShape.circle),
                                  child: const Icon(Icons.camera_alt, color: Color(0xFF22C55E), size: 28),
                                ),
                                const SizedBox(height: 12),
                                const Text('Add Event Cover Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(height: 4),
                                Text('Supports: JPG, PNG • Max 5MB', style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                
                // Title
                const Text('Event Title', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _titleCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g., Weekend Park Cleanup',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                  ),
                  validator: (v) => v!.isEmpty ? 'Enter a title' : null,
                ),
                const SizedBox(height: 24),
                
                // Category
                const Text('Category', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _categories.map((c) {
                      final isSelected = _selectedCategory == c;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedCategory = c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? const Color(0xFF22C55E) : Colors.white,
                              border: Border.all(color: isSelected ? const Color(0xFF22C55E) : Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              c[0].toUpperCase() + c.substring(1),
                              style: TextStyle(color: isSelected ? Colors.white : Colors.black87, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 24),

                // Description
                const Text('Description', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: 'Tell the community what this event is about, what to bring, etc...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
                  ),
                  validator: (v) => v!.isEmpty ? 'Enter a description' : null,
                ),
                const SizedBox(height: 24),

                // Event Date & Time (single picker)
                Row(
                  children: const [
                    Icon(Icons.calendar_today, size: 16, color: Color(0xFF22C55E)),
                    SizedBox(width: 8),
                    Text('Event Date & Time', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _pickDateTime,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _startsAt != null
                              ? DateFormat('EEEE, MMM d, yyyy  •  h:mm a').format(_startsAt!)
                              : 'Select date and time',
                          style: TextStyle(
                            color: _startsAt != null ? Colors.black87 : Colors.grey.shade500,
                            fontSize: 15,
                          ),
                        ),
                        Icon(Icons.calendar_month, color: Colors.grey.shade500, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Location Placeholder
                Row(
                  children: const [
                    Icon(Icons.location_on, size: 16, color: Color(0xFF22C55E)),
                    SizedBox(width: 8),
                    Text('Location', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 12),
                LocationPickerField(
                  selectedLocation: _latitude != null && _longitude != null 
                      ? LatLng(_latitude!, _longitude!) 
                      : null,
                  address: _locationAddress ?? '',
                  onLocationSelected: (location, address) {
                    setState(() {
                      _latitude = location.latitude;
                      _longitude = location.longitude;
                      _locationAddress = address;
                      // Fallback name generation or user input (here using short address)
                      _locationName = address.split(',').first;
                    });
                  },
                ),
                if (_locationName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      _locationAddress ?? '',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ),
                
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.verified_user, color: Colors.blue.shade400, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Ensure the location is a safe, public space. Exact location details will be visible to everyone on the platform.',
                        style: TextStyle(color: Colors.blue.shade800, fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // RSVP Info Banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF22C55E).withOpacity(0.4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Color(0xFF22C55E),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.how_to_reg, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'RSVP enabled for all events',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Attendees pay a ₹9 non-refundable promise fee via Razorpay to confirm their spot. This keeps sessions spam-free and supports GiveLocally\'s mission.',
                              style: TextStyle(color: Colors.grey.shade700, fontSize: 12, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                
                // Submit target
                ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF22C55E),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: const Text('Publish Event', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
    );
  }
}
