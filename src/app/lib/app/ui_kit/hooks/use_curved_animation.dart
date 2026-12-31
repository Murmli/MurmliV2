import 'package:flutter/animation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../foundations/app_motion.dart';

CurvedAnimation useCurvedAnimation(Animation<double> parent) {
  final curved = useMemoized(
    () => CurvedAnimation(
      parent: parent,
      curve: AppMotion.curve,
      reverseCurve: AppMotion.reverseCurve,
    ),
    [parent],
  );
  useEffect(() => curved.dispose, [curved]);
  return curved;
}
