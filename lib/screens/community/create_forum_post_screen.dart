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
  String _selectedCategory = 'general_chat';
  bool _isPublishing = false;

  int get titleLength => _titleController.text.length;
  int get bodyLength => _bodyController.text.length;
  bool get isFormValid => titleLength > 0 && bodyLength > 0;

  final List<Map<String, dynamic>> _categoriesData = [
    {'label': 'General Chat', 'value': 'general_chat', 'color': const Color(0xFFA855F7), 'icon': Icons.chat_bubble_outline},
    {'label': 'Success Stories', 'value': 'success_stories', 'color': const Color(0xFFF59E0B), 'icon': Icons.auto_awesome},
    {'label': 'Donation Help', 'value': 'donation_help', 'color': const Color(0xFF3B82F6), 'icon': Icons.handshake_outlined},
    {'label': 'Support', 'value': 'support', 'color': const Color(0xFFEF4444), 'icon': Icons.volunteer_activism},
  ];

  @override
  void initState() {
    super.initState();
    _titleController.addListener(() => setState(() {}));
    _bodyController.addListener(() => setState(() {}));
  }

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
      
      final postId = await ApiService().createForumPost(
        category: _selectedCategory,
        title: title,
        body: body,
        city: city,
        latitude: user?.latitude,
        longitude: user?.longitude,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post published successfully!')),
        );
        ref.read(forumPostsProvider.notifier).loadPosts(isRefresh: true);
        context.pop();
      }
    } catch (e) {
      final isReachable = await ApiService().checkFirebaseReachability();
      if (mounted) {
        setState(() => _isPublishing = false);
        String errorMsg = e.toString();
        if (!isReachable) {
          errorMsg = "Network Error: Google API servers are unreachable. Try toggling Airplane Mode or check your phone's DNS/Firewall.";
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
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(left: 20, right: 20, top: 10, bottom: 20),
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Start a Discussion', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Color(0xFF1E293B))),
                const SizedBox(height: 6),
                const Text('Share what\'s on your mind with the local community.', style: TextStyle(color: Color(0xFF64748B), fontSize: 15)),
              ],
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              color: const Color(0xFFF6F8F6),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Category Picker
                    Row(
                      children: const [
                        Icon(Icons.people_outline, size: 16, color: Color(0xFF1E4B33)),
                        SizedBox(width: 8),
                        Text('CATEGORY', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.2, color: Color(0xFF1E293B))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: _categoriesData.map((cat) {
                        final isSelected = _selectedCategory == cat['value'];
                        final color = cat['color'] as Color;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedCategory = cat['value']),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? color : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: isSelected ? color : color.withOpacity(0.2), width: 1.5),
                              boxShadow: isSelected ? [BoxShadow(color: color.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))] : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(cat['icon'], size: 16, color: isSelected ? Colors.white : color),
                                const SizedBox(width: 8),
                                Text(
                                  cat['label'],
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : color,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
                                ]
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 32),

                    // Title
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('TITLE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.2, color: Color(0xFF1E293B))),
                        Text('$titleLength/100', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: const Color(0xFF94A3B8))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _titleController,
                      maxLength: 100,
                      decoration: InputDecoration(
                        hintText: 'Give your post a clear title',
                        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                        filled: true,
                        fillColor: Colors.transparent,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFD1E5D5), width: 1.5)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF22C55E), width: 2)),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Body
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('DETAILS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1.2, color: Color(0xFF1E293B))),
                        Text('$bodyLength/500', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: const Color(0xFF94A3B8))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _bodyController,
                      maxLines: 8,
                      maxLength: 500,
                      decoration: InputDecoration(
                        hintText: 'What would you like to discuss?',
                        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                        filled: true,
                        fillColor: Colors.transparent,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFD1E5D5), width: 1.5)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF22C55E), width: 2)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('💡', style: TextStyle(fontSize: 14)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Be specific and kind — great discussions start with clear context.',
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 13, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            onPressed: isFormValid && !_isPublishing ? _publishPost : null,
            icon: _isPublishing
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Icon(Icons.edit_note, size: 24, color: isFormValid ? Colors.white : const Color(0xFF88D4A1)),
            label: Text(
              _isPublishing ? 'Publishing...' : 'Publish Discussion',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isFormValid ? Colors.white : const Color(0xFF88D4A1),
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF22C55E),
              disabledBackgroundColor: const Color(0xFFE6F4EA),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
          ),
        ),
      ),
    );
  }
}
