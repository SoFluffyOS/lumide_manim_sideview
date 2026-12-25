import 'package:lumide_manim_sideview/src/models/manim_config.dart';

/// Lifecycle status of a Manim render job.
enum JobStatus {
  newJob,
  running,
  active,
  error,
}

/// A render job tied to a Python source file.
class ManimJob {
  ManimJob({required this.config, this.status = JobStatus.newJob});

  final RunningConfig config;
  JobStatus status;
}

/// Tracks active Manim jobs keyed by source file path.
class JobManager {
  final Map<String, ManimJob> _jobs = {};

  bool get isEmpty => _jobs.isEmpty;

  ManimJob addJob(RunningConfig config) =>
      _jobs[config.srcPath] = ManimJob(config: config);

  ManimJob? getJob(String srcPath) => _jobs[srcPath];

  bool hasJob(String srcPath) => _jobs.containsKey(srcPath);

  void removeJob(String srcPath) => _jobs.remove(srcPath);

  void removeAll() => _jobs.clear();
}
