class AddRecoveryAttemptsToRecordings < ActiveRecord::Migration[8.1]
  def change
    # How many times RecoverStuckRecordingsJob restarted this recording, so it can't loop forever.
    add_column :recordings, :recovery_attempts, :integer, null: false, default: 0
    add_index :recordings, [ :status, :updated_at ]
  end
end
