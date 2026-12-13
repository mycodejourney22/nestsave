# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn
]

# Self-assessment answers and anonymous company feedback: never written to logs.
# (Also applied to ActiveRecord inspect output and SQL bind logging.)
Rails.application.config.filter_parameters += [
  /\Acompany_feedback\z/, /\Aself_assessment\.scores\.\w+\.comment\z/,
  :standout_moment, :proudest_work, :learned, :biggest_challenge, :frustrations, :do_differently,
  :previous_goals_review, :outside_work_note, :manager_one_thing, :shout_out_reason,
  :goals, :skills_to_develop, :career_direction, :support_needed, :discuss_in_one_to_one,
  :recommend_score, :recommend_reason, :likes_most, :likes_least, :tools_missing,
  :management_suggestions, :feels_informed, :sees_self_here_next_year, :has_tools
]
