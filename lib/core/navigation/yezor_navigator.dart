import 'package:flutter/material.dart';

abstract final class YezorNavigator {
  static final GlobalKey<NavigatorState> key = GlobalKey<NavigatorState>();

  const YezorNavigator._();
}
