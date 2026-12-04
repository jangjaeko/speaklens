require "test_helper"

class Recordings::RetriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
    @recording = recordings(:two).tap { |r| r.update!(user: users(:one)) }
    @recording.utterances.delete_all
    @recording.update!(status: :failed, error_message: "We couldn't transcribe this recording.")
  end

  def attach_audio
    @recording.audio.attach(io: file_fixture("sample.wav").open, filename: "sample.wav")
  end

  test "transcribes a failed recording again while its audio exists" do
    attach_audio

    post recording_retry_path(@recording)

    assert_redirected_to recording_path(@recording)
    assert_predicate @recording.reload, :uploaded?
    assert_nil @recording.error_message
    assert_enqueued_with job: TranscribeRecordingJob, args: [ @recording ]
  end

  test "can't retry once the audio is gone" do
    post recording_retry_path(@recording)

    assert_equal "This recording can't be retried. Please upload it again.", flash[:alert]
    assert_no_enqueued_jobs only: TranscribeRecordingJob
  end

  test "show offers to try again only when it can" do
    get recording_path(@recording)
    assert_select "button", text: "Try again", count: 0

    attach_audio
    get recording_path(@recording)
    assert_select "button", text: "Try again"
  end

  test "cannot retry another user's recording" do
    other = recordings(:one).tap { |r| r.update!(user: users(:two), status: :failed) }

    post recording_retry_path(other)

    assert_response :not_found
  end
end
