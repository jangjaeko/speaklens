require "test_helper"

class RecoverStuckRecordingsJobTest < ActiveJob::TestCase
  setup do
    @recording = recordings(:one)
  end

  def stick(status, attempts: 0)
    @recording.update!(status: status, recovery_attempts: attempts)
    @recording.update_column(:updated_at, 20.minutes.ago)
  end

  def attach_audio
    @recording.audio.attach(io: file_fixture("sample.wav").open, filename: "sample.wav")
  end

  test "restarts a transcription that was abandoned while its audio still exists" do
    attach_audio
    stick :transcribing

    assert_enqueued_with(job: TranscribeRecordingJob, args: [ @recording ]) { RecoverStuckRecordingsJob.perform_now }

    assert_predicate @recording.reload, :uploaded?
    assert_equal 1, @recording.recovery_attempts
  end

  test "restarts an abandoned analysis" do
    stick :analyzing

    assert_enqueued_with(job: AnalyzeRecordingJob, args: [ @recording ]) { RecoverStuckRecordingsJob.perform_now }

    assert_predicate @recording.reload, :analyzing?
  end

  test "fails a recording whose audio was lost" do
    stick :transcribing

    assert_no_enqueued_jobs(only: TranscribeRecordingJob) { RecoverStuckRecordingsJob.perform_now }

    assert_predicate @recording.reload, :failed?
    assert_match "audio was lost", @recording.error_message
  end

  test "gives up after the maximum number of attempts" do
    stick :analyzing, attempts: Recording::MAX_RECOVERY_ATTEMPTS

    assert_no_enqueued_jobs(only: AnalyzeRecordingJob) { RecoverStuckRecordingsJob.perform_now }

    assert_predicate @recording.reload, :failed?
    assert_match "kept stopping", @recording.error_message
  end

  test "leaves recordings that are still being worked on alone" do
    @recording.update!(status: :transcribing)

    RecoverStuckRecordingsJob.perform_now

    assert_predicate @recording.reload, :transcribing?
  end

  test "leaves finished recordings alone" do
    @recording.update!(status: :completed)
    @recording.update_column(:updated_at, 1.day.ago)

    RecoverStuckRecordingsJob.perform_now

    assert_predicate @recording.reload, :completed?
  end
end
