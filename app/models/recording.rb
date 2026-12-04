class Recording < ApplicationRecord
  # Browser recordings are about 1 MB per minute; allow double that plus some headroom.
  AUDIO_SIZE_PER_MINUTE = 2.megabytes
  AUDIO_SIZE_HEADROOM = 5.megabytes
  # Chrome records audio/webm, Safari audio/mp4. Content sniffing can label either as video/*.
  ALLOWED_AUDIO_TYPES = %w[audio/webm audio/mp4 audio/mpeg audio/ogg audio/wav audio/x-wav video/webm video/mp4].freeze

  belongs_to :user
  has_one_attached :audio
  has_one :analysis, dependent: :destroy
  has_many :utterances, -> { order(:start_ms) }, dependent: :delete_all, inverse_of: :recording

  # After every change, tell open pages showing this recording to reload themselves.
  broadcasts_refreshes

  enum :status, {
    uploaded: "uploaded",
    transcribing: "transcribing",
    awaiting_speaker: "awaiting_speaker",
    analyzing: "analyzing",
    completed: "completed",
    failed: "failed"
  }, validate: true

  # Checkbox on the upload form. Not a column: we store when consent was given instead.
  attribute :consent, :boolean
  before_validation :record_consent_time, if: :consent

  validates :consent_confirmed_at, presence: { message: "is required. Let the other person know you're recording." }
  validate :audio_must_be_valid, on: :create

  def max_duration
    user.max_recording_minutes.minutes
  end

  def max_audio_size
    user.max_recording_minutes * AUDIO_SIZE_PER_MINUTE + AUDIO_SIZE_HEADROOM
  end

  # A recording still "in progress" this long after its last update was almost certainly
  # orphaned: the process running its job was killed (e.g. out of memory or a deploy).
  STUCK_AFTER = 15.minutes
  MAX_RECOVERY_ATTEMPTS = 2

  scope :stuck, -> { where(status: %i[uploaded transcribing analyzing]).where(updated_at: ...STUCK_AFTER.ago) }

  # The audio may be gone even if the attachment record exists: Render's disk is wiped on restart.
  def audio_available?
    audio.attached? && audio.blob.service.exist?(audio.key)
  end

  # Restarts the job a killed process abandoned, or marks the recording failed if it can't.
  def recover
    job = recovery_job
    if job
      update!(status: (analyzing? ? :analyzing : :uploaded), recovery_attempts: recovery_attempts + 1)
      job.perform_later(self)
    else
      update!(status: :failed, error_message: recovery_failure_message)
    end
  end

  # The user's "Try again" after a failed transcription, while the audio still exists.
  def retryable?
    failed? && utterances.none? && audio_available?
  end

  def retry_transcription
    return false unless retryable?

    update(status: :uploaded, error_message: nil, recovery_attempts: 0)
  end

  # Speaker numbers that appear in the transcript, e.g. [0, 1].
  def speakers
    utterances.reorder(:speaker).distinct.pluck(:speaker)
  end

  # "I am Speaker A". Returns false if the recording isn't waiting for this, or the speaker isn't in it.
  def select_speaker(speaker)
    return false unless awaiting_speaker? && speakers.include?(speaker)

    update(my_speaker: speaker, status: :analyzing)
  end

  # Analysis can be (re)started once the recording is done and has no successful analysis yet,
  # e.g. it was recorded before AI feedback existed, or Claude was unavailable.
  def analyzable?
    completed? && my_speaker.present? && !analysis&.completed?
  end

  def restart_analysis
    return false unless analyzable?

    transaction do
      analysis&.destroy!
      analyzing!
    end
  end

  private
    def recovery_job
      return if recovery_attempts >= MAX_RECOVERY_ATTEMPTS

      if analyzing?
        AnalyzeRecordingJob
      elsif audio_available?
        TranscribeRecordingJob
      end
    end

    def recovery_failure_message
      if recovery_attempts >= MAX_RECOVERY_ATTEMPTS
        "Processing kept stopping. Please try again later."
      else
        "The audio was lost before it could be transcribed. Please upload it again."
      end
    end

    def record_consent_time
      self.consent_confirmed_at ||= Time.current
    end

    def audio_must_be_valid
      if !audio.attached?
        errors.add(:audio, "must be attached")
      elsif !audio.content_type.in?(ALLOWED_AUDIO_TYPES)
        errors.add(:audio, "must be an audio file")
      elsif audio.byte_size > max_audio_size
        errors.add(:audio, "must be smaller than #{max_audio_size / 1.megabyte} MB")
      end
    end
end
