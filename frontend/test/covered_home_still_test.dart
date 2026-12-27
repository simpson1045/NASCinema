import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/models/franchise.dart';
import 'package:nascinema/screens/big_picture/bp_franchise_tile.dart';

/// Home stays mounted under a playing movie. A Flutter frame there makes
/// Windows re-compose the window over mpv and can drop a frame of the film, so
/// a focused tile's 4 s slideshow must not redraw while it's covered.
void main() {
  testWidgets('a focused tile holds still while another page covers it',
      (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
      navigatorKey: nav,
      home: Scaffold(
        body: BpFranchiseTile(
          franchise: Franchise(
              id: 1, name: 'Christmas', count: 2, backdropPaths: ['/a', '/b']),
          focused: true,
          onTap: () {},
          width: 320,
          height: 180,
        ),
      ),
    ));

    Future<int> framesOver(int seconds) async {
      var frames = 0;
      for (var i = 0; i < seconds * 10; i++) {
        await t.binding.delayed(const Duration(milliseconds: 100));
        if (t.binding.hasScheduledFrame) {
          frames++;
          await t.pump();
        }
      }
      return frames;
    }

    expect(await framesOver(9), greaterThan(0), reason: 'slideshow runs');

    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('movie'))));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await framesOver(2); // whatever was mid-animation settles
    expect(await framesOver(20), 0, reason: 'covered home must not redraw');

    nav.currentState!.pop();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(await framesOver(9), greaterThan(0), reason: 'and it resumes');
    await t.pumpWidget(const SizedBox());
  });
}
