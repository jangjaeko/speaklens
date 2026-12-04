# POST /recordings/:recording_id/retry — transcribe a failed recording again while its audio still exists.
class Recordings::RetriesController < ApplicationController
  def create
    @recording = Current.user.recordings.find(params[:recording_id])

    if @recording.retry_transcription
      TranscribeRecordingJob.perform_later(@recording)
      redirect_to @recording, notice: "Trying again..."
    else
      redirect_to @recording, alert: "This recording can't be retried. Please upload it again."
    end
  end
end
