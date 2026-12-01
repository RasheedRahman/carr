import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

class SkeletonWrapper extends StatelessWidget {
  final bool loading;
  final Widget child;
  final Widget? skeletonChild;

  const SkeletonWrapper(
      {super.key,
      required this.loading,
      required this.child,
      this.skeletonChild});

  @override
  Widget build(BuildContext context) {
    if (!loading) return child;
    return Skeletonizer(
      enabled: true,
      child: skeletonChild ?? child,
    );
  }
}
