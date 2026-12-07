# An opening can now be for several studios (teams), or all of them, and the
# applicant picks the one they're applying to. The studio moves from the
# opening (job_openings.team_id) to the application (job_applications.team_id).
class AddStudiosToJobOpenings < ActiveRecord::Migration[7.1]
  def up
    create_table :job_opening_teams, id: :uuid do |t|
      t.references :job_opening, type: :uuid, null: false, foreign_key: true, index: false
      t.references :team,        type: :uuid, null: false, foreign_key: true
      t.timestamps
    end
    add_index :job_opening_teams, [:job_opening_id, :team_id], unique: true

    add_column :job_openings, :all_teams, :boolean, null: false, default: false
    add_reference :job_applications, :team, type: :uuid, foreign_key: true

    execute <<~SQL
      INSERT INTO job_opening_teams (id, job_opening_id, team_id, created_at, updated_at)
      SELECT gen_random_uuid(), id, team_id, NOW(), NOW()
      FROM job_openings WHERE team_id IS NOT NULL
    SQL
    execute <<~SQL
      UPDATE job_applications SET team_id = job_openings.team_id
      FROM job_openings
      WHERE job_applications.job_opening_id = job_openings.id AND job_openings.team_id IS NOT NULL
    SQL

    remove_reference :job_openings, :team, type: :uuid, foreign_key: true, index: true
  end

  def down
    add_reference :job_openings, :team, type: :uuid, foreign_key: true
    execute <<~SQL
      UPDATE job_openings SET team_id = (
        SELECT jot.team_id FROM job_opening_teams jot
        WHERE jot.job_opening_id = job_openings.id ORDER BY jot.created_at LIMIT 1
      )
    SQL
    remove_reference :job_applications, :team, type: :uuid, foreign_key: true
    remove_column :job_openings, :all_teams
    drop_table :job_opening_teams
  end
end
