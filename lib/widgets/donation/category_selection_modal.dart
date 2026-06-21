import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../routes/app_router.dart';
import '../../screens/donation/request_item_screen.dart';

class CategorySelectionModal extends StatelessWidget {
  const CategorySelectionModal({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "What are you giving?",
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          GridView.count(
            shrinkWrap: true,
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.1,
            children: [
              _categoryBtn(context, "Food", Icons.apple, Colors.orange),
              _categoryBtn(context, "Appliances", Icons.tv, Colors.blue),
              _categoryBtn(context, "Stationery", Icons.book, Colors.purple),
              _categoryBtn(context, "Clothes", Icons.checkroom, Colors.teal),
              _categoryBtn(context, "Toys & Games", Icons.toys, Colors.pink),
              _categoryBtn(context, "Blood", Icons.bloodtype, Colors.red),
            ],
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              Navigator.pop(context); // Close modal
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const RequestItemScreen(),
                ),
              );
            },
            icon: const Icon(Icons.shopping_bag_outlined, color: Colors.green, size: 22),
            label: const Text(
              "Need something? Request an Item",
              style: TextStyle(
                color: Colors.green,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryBtn(BuildContext context, String title, IconData icon, Color color) {
    return InkWell(
      onTap: () {
        Navigator.pop(context); // Close modal
        
        String route;
        switch (title.toLowerCase()) {
          case 'food':
            route = AppRouter.postFood;
            break;
          case 'appliances':
            route = AppRouter.postAppliances;
            break;
          case 'blood':
            route = AppRouter.postBlood;
            break;
          case 'stationery':
            route = AppRouter.postStationery;
            break;
          case 'clothes':
            route = AppRouter.postClothes;
            break;
          case 'toys & games':
            route = AppRouter.postToys;
            break;
          default:
            route = AppRouter.home;
        }
        
        context.push(route);
      },
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }
}