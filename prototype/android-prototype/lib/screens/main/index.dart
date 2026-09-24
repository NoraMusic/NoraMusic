import 'package:flutter/material.dart';

import 'discover_screen.dart';
import 'library_screen.dart';
import 'profile_screen.dart';
import 'together_screen.dart';

final mainScreenBuilders = <String, Widget Function()>{
  'discover': () => const DiscoverScreen(),
  'library': () => const LibraryScreen(),
  'together': () => const TogetherScreen(),
  'profile': () => const ProfileScreen(),
};
