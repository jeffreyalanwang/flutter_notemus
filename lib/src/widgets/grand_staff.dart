// lib/src/widgets/grand_staff.dart
//
// Public widget that renders a multi-staff system (grand staff / ensemble) from
// a [StaffGroup]: the staves are stacked vertically, aligned on a shared
// horizontal grid, and connected by a brace/bracket and continuous barlines.

import 'package:flutter/foundation.dart';
// material_ui replaces this from Flutter 3.47, but the package supports
// Flutter >=3.0.0, so it stays on the framework's own library for now.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'package:notemus_core/notemus_core.dart' show VerticalSpacing;

import '../../core/core.dart';
import '../interaction/score_taps.dart';
import '../playback/playback_plan.dart';
import '../layout/spacing/spacing.dart' show SpacingPreferences;
import '../rendering/grand_staff_painter.dart';
import '../smufl/smufl_metadata_loader.dart';
import '../theme/music_score_theme.dart';

/// Renders a whole [Score] — each of its [StaffGroup]s as a [GrandStaff],
/// stacked vertically. A single-group score (piano, SATB) renders as one
/// grand staff; a multi-group score (e.g. choir + piano) stacks the groups.
///
/// ```dart
/// ScoreView(score: MusicXMLParser.scoreFromMusicXML(xml));
/// ```
class const ScoreView({
  super.key,
  required final Score score,
  final MusicScoreTheme theme = const MusicScoreTheme(),
  final double staffSpace = 12.0,

  /// See [GrandStaff.onNoteTap].
  final ValueChanged<ScoreNoteTap>? onNoteTap,

  /// See [GrandStaff.onMeasureTap].
  final ValueChanged<ScoreMeasureTap>? onMeasureTap,

  /// See [GrandStaff.playbackPosition].
  final ValueListenable<PlaybackPosition?>? playbackPosition,

  /// See [GrandStaff.spacingPreferences].
  final SpacingPreferences? spacingPreferences,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final groups = score.staffGroups;
    if (groups.isEmpty) return const SizedBox.shrink();
    // All groups on one unified horizontal grid (a true multi-section system).
    return GrandStaff(
      groups: groups,
      theme: theme,
      staffSpace: staffSpace,
      onNoteTap: onNoteTap,
      onMeasureTap: onMeasureTap,
      playbackPosition: playbackPosition,
      spacingPreferences: spacingPreferences,
    );
  }
}

/// Renders a [StaffGroup] as a vertically-stacked, horizontally-aligned system
/// (e.g. a piano grand staff or an SATB / ensemble group).
///
/// ```dart
/// GrandStaff(
///   group: StaffGroup(
///     staves: [trebleStaff, bassStaff],
///     bracket: BracketType.brace,
///   ),
/// )
/// ```
///
/// Wraps into stacked systems when the music is wider than one line. For a
/// single staff use [MusicScore] instead; for a whole [Score] use [ScoreView].
class const GrandStaff({
  super.key,

  /// The staves (and their brace/bracket) to render together. Provide this or
  /// [groups].
  final StaffGroup? group,

  /// Multiple groups rendered on one unified grid (ensemble / full score).
  final List<StaffGroup>? groups,

  /// Visual theme.
  final MusicScoreTheme theme = const MusicScoreTheme(),

  /// Staff space in logical pixels.
  final double staffSpace = 12.0,

  /// Baseline-to-baseline vertical distance between adjacent staves, fixed.
  /// When given (and [verticalSpacing] is not), every staff is this far from
  /// the next, whatever the ink, as before adaptive spacing existed.
  final double? staffGap,

  /// How the staves and systems are spaced vertically. Null: adaptive
  /// ([VerticalSpacing]'s defaults: at least 11 staff spaces from middle
  /// line to middle line, more where the ink needs it), unless [staffGap] is
  /// given.
  final VerticalSpacing? verticalSpacing,

  /// Called when a note is tapped, with the very [Note] from the caller's
  /// staff (a tap on a chord reports its nearest note) and the bar and staff
  /// it is on. Resolved through `ScoreHitTester`, so the stem and flag count
  /// as the note too.
  final ValueChanged<ScoreNoteTap>? onNoteTap,

  /// Called when a tap lands inside a bar's horizontal span, with its index
  /// and printed number and the staff nearest the tap. Fires together with
  /// [onNoteTap] when the tap is also on a note.
  final ValueChanged<ScoreMeasureTap>? onMeasureTap,

  /// Where playback is, for a cursor drawn across every staff of the system
  /// — typically a `ValueNotifier` set from `PlaybackPlan.positionAt` on each
  /// clock tick. Its own layer: a tick repaints one line, not the notation.
  /// Coloured by `MusicScoreTheme.playheadColor`.
  final ValueListenable<PlaybackPosition?>? playbackPosition,

  /// Horizontal spacing. Null is `SpacingPreferences.normal`;
  /// `SpacingPreferences.legacy` keeps the spacing of the 3.x releases.
  final SpacingPreferences? spacingPreferences,
}) extends StatefulWidget {
  this
    : assert(group != null || groups != null, 'Provide either group or groups');

  List<StaffGroup> get _groups => groups ?? [group!];

  @override
  State<GrandStaff> createState() => _GrandStaffState();
}

class _GrandStaffState extends State<GrandStaff> {
  /// Owned by the widget (not created per build) so the scroll offset survives
  /// a rebuild — a theme change or a hot reload used to be able to jump the
  /// reader back to bar 1.
  final ScrollController _horizontalController = ScrollController();

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 800.0;
        return SizedBox(
          width: maxWidth,
          child: SingleChildScrollView(
            controller: _horizontalController,
            scrollDirection: Axis.horizontal,
            child: RawWidthGrandStaff(
              groups: widget._groups,
              theme: widget.theme,
              staffSpace: widget.staffSpace,
              staffGap: widget.staffGap,
              verticalSpacing: widget.verticalSpacing,
              onNoteTap: widget.onNoteTap,
              onMeasureTap: widget.onMeasureTap,
              playbackPosition: widget.playbackPosition,
              spacingPreferences: widget.spacingPreferences,
              maxWidth: maxWidth,
            ),
          ),
        );
      },
    );
  }
}

/// A version of [GrandStaff] that does not constrain its width 
/// (but does wrap contents, when possible, if a max width is suggested).
/// 
/// This allows the caller to implement horizontal scrolling themselves,
/// and also allows the caller to provide an infinite max width to 
/// disable wrapping and render a single system.
class const RawWidthGrandStaff({
  super.key,

  required final List<StaffGroup> groups,
  final MusicScoreTheme theme = const MusicScoreTheme(),
  final double staffSpace = 12.0,

  /// See [GrandStaff.staffGap].
  final double? staffGap,

  /// See [GrandStaff.verticalSpacing].
  final VerticalSpacing? verticalSpacing,

  /// See [GrandStaff.onNoteTap].
  final ValueChanged<ScoreNoteTap>? onNoteTap,

  /// See [GrandStaff.onMeasureTap].
  final ValueChanged<ScoreMeasureTap>? onMeasureTap,

  /// See [GrandStaff.playbackPosition].
  final ValueListenable<PlaybackPosition?>? playbackPosition,

  /// See [GrandStaff.spacingPreferences].
  final SpacingPreferences? spacingPreferences,

  /// The available width for the canvas to paint on.
  ///
  /// If finite, the painter will wrap the grand staff into multiple systems to fit within this width;
  /// however, because line breaks only occur on bar lines, the widget's actual width may exceed this value.
  ///
  /// If infinite, the widget will paint the grand staff in a single system without wrapping.
  final double maxWidth = .infinity,
}) extends StatefulWidget {
  @override
  State<RawWidthGrandStaff> createState() => _RawWidthGrandStaffState();
}

class _RawWidthGrandStaffState extends State<RawWidthGrandStaff> {
  late Future<void> _metadataFuture;
  late SmuflMetadata _metadata;

  @override
  void initState() {
    super.initState();
    _metadata = SmuflMetadata();
    _metadataFuture = _metadata.load();
  }

  /// Stacks the playback cursor layer over [child] when there is a position
  /// to follow.
  Widget _withPlayhead(GrandStaffPainter painter, Size size, Widget child) {
    final position = widget.playbackPosition;
    if (position == null) return child;
    return Stack(
      children: [
        RepaintBoundary(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: GrandStaffPlayheadPainter(
                  position: position,
                  layout: painter,
                  color:
                      widget.theme.playheadColor ??
                      widget.theme.noteheadColor.withValues(alpha: 0.65),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Wraps [child] in a tap detector only when a callback wants taps, so a
  /// plain score stays out of the gesture arena (and keeps scrolling crisp).
  Widget _tappable(GrandStaffPainter painter, Widget child) {
    final onNoteTap = widget.onNoteTap;
    final onMeasureTap = widget.onMeasureTap;
    if (onNoteTap == null && onMeasureTap == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        if (onMeasureTap != null) {
          final bar = painter.measureTapAt(
            details.localPosition,
            globalPosition: details.globalPosition,
          );
          if (bar != null) onMeasureTap(bar);
        }
        if (onNoteTap != null) {
          final note = painter.noteTapAt(
            details.localPosition,
            globalPosition: details.globalPosition,
          );
          if (note != null) onNoteTap(note);
        }
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _metadataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Failed to load metadata: ${snapshot.error}'),
          );
        }
        if (widget.groups.every((g) => g.staves.isEmpty)) {
          return const SizedBox.shrink();
        }

        final painter = GrandStaffPainter(
          groups: widget.groups,
          staffSpace: widget.staffSpace,
          metadata: _metadata,
          theme: widget.theme,
          availableWidth: widget.maxWidth,
          staffGap: widget.staffGap,
          verticalSpacing: widget.verticalSpacing,
          spacingPreferences: widget.spacingPreferences,
        );

        final size = Size(painter.contentWidth, painter.totalHeight);

        return SizedBox.fromSize(
          size: size,
          child: _tappable(
            painter,
            _withPlayhead(
              painter,
              size,
              CustomPaint(size: size, painter: painter),
            ),
          ),
        );
      },
    );
  }
}

/// The cursor layer of [GrandStaff]: one line across the system, placed by
/// [GrandStaffPainter.playheadAt], repainted on its own when [position]
/// changes.
class GrandStaffPlayheadPainter extends CustomPainter {
  GrandStaffPlayheadPainter({
    required this.position,
    required this.layout,
    required this.color,
  }) : super(repaint: position);

  final ValueListenable<PlaybackPosition?> position;
  final GrandStaffPainter layout;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = position.value;
    if (p == null) return;
    final at = layout.playheadAt(p);
    if (at == null) return;
    final width = layout.staffSpace * 0.25;
    canvas.drawLine(
      Offset(at.x, at.top),
      Offset(at.x, at.bottom),
      Paint()
        ..color = color
        ..strokeWidth = width < 1.0 ? 1.0 : width,
    );
  }

  @override
  bool shouldRepaint(GrandStaffPlayheadPainter old) =>
      !identical(old.position, position) ||
      !identical(old.layout, layout) ||
      old.color != color;
}
