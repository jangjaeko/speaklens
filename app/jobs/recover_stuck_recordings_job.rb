# Runs every 10 minutes (config/recurring.yml). When a process is killed mid-job, Solid Queue
# marks the job failed without running our retry_on/discard_on handlers, so the recording would
# stay "Transcribing" or "Analyzing" forever. This finds those and restarts or fails them.
class RecoverStuckRecordingsJob < ApplicationJob
  queue_as :default

  def perform
    Recording.stuck.find_each do |recording|
      Rails.logger.info("[RecoverStuckRecordingsJob] recording #{recording.id} stuck in #{recording.status}")
      recording.recover
    end
  end
end
