import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import '../../providers/forum_provider.dart';
import '../../widgets/app_header.dart';
import '../../services/api_service.dart';
import '../auth/location_confirmation_screen.dart';
import 'package:go_router/go_router.dart';

class CreateForumPostScreen extends ConsumerStatefulWidget {
  const CreateForumPostScreen({super.key});

  @override
  ConsumerState<CreateForumPostScreen> createState() => _CreateForumPostScreenState();
}

class _CreateForumPostScreenState extends ConsumerState<CreateForumPostScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  String _selectedCategory = 'general';
  bool _isPublishing = false;

  final List<Map<String, String>> _categories = [
    {'label': 'General Chat', 'value': 'general'},
    {'label': 'Donation Help', 'value': 'donation_help'},
    {'label': 'Local Events', 'value': 'events'},
    {'label': 'Success Stories', 'value': 'success_stories'},
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _publishPost() async {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();

    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all fields')),
      );
      return;
    }

    setState(() => _isPublishing = true);

    try {
      final user = ref.read(userModelProvider).value;
      String rawCity = user?.area ?? user?.address ?? 'unknown';
      final city = rawCity.trim().toLowerCase();
      
      debugPrint("CREATE_FORUM: Publishing post for city: '$city'");

      final postId = await ApiService().createForumPost(
        category: _selectedCategory,
        title: title,
        body: body,
        city: city,
        latitude: user?.latitude,
        longitude: user?.longitude,
      );

      if (mounted) {
        // Success
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post published successfully!')),
        );
        // Refresh posts list
        ref.read(forumPostsProvider.notifier).loadPosts(isRefresh: true);
        context.pop();
      }
    } catch (e) {
      // Diagnostic check: Is Google even reachable?
      final isReachable = await ApiService().checkFirebaseReachability();
      
      if (mounted) {
        setState(() => _isPublishing = false);
        String errorMsg = e.toString();
        
        if (!isReachable) {
          errorMsg = "Network Error: Google API servers are unreachable. Try toggling Airplane Mode or check your phone's DNS/Firewall.";
        } else if (errorMsg.contains('UnknownHostException')) {
          errorMsg = "Network error: Unable to resolve server address. Check your internet connection.";
        } else if (errorMsg.contains('timeout')) {
          errorMsg = "Request timed out. The server is reachable but your connection is too slow. Please try again.";
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg), 
            duration: const Duration(seconds: 7),
            action: SnackBarAction(label: 'Retry', onPressed: _publishPost),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppHeader(
        location: ref.watch(userAreaProvider) ?? "Your Location",
        showBackButton: true,
        onMenuTap: () => Scaffold.of(context).openEndDrawer(),
        onLocationTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const LocationConfirmationScreen(
                navigateToProfileSetup: false,
              ),
            ),
          ).then((_) {
            ref.invalidate(userModelProvider);
          });
        },
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Start a Discussion',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
            const SizedBox(height: 8),
            const Text(
              'Share what\'s on your mind with the local community.',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 30),

            // Category Picker
            const Text('Category', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCategory,
                  isExpanded: true,
                  items: _categories.map((cat) {
                    return DropdownMenuItem(
                      value: cat['value'],
                      child: Text(cat['label']!),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Title
            const Text('Title', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                hintText: 'Give your post a clear title',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
              ),
            ),
            const SizedBox(height: 24),

            // Body
            const Text('Details', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: _bodyController,
              maxLines: 8,
              decoration: InputDecoration(
                hintText: 'What would you like to discuss?',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
              ),
            ),
            const SizedBox(height: 32),

            // Publish Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isPublishing ? null : _publishPost,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF22C55E),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _isPublishing
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          const Text('Publishing (may take 60s)...', style: TextStyle(fontSize: 14)),
                        ],
                      )
                    : const Text('Publish Discussion', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
