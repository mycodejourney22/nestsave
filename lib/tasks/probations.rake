namespace :probations do
  desc "Start probations for active employees who joined in the last 3 months and have none. " \
       "Run once by hand after deploy. Optional: COMPANY=<slug>"
  task backfill: :environment do
    company = ENV["COMPANY"].presence && Company.kept.find_by!(slug: ENV["COMPANY"])
    Probations::BackfillService.call(company: company, io: $stdout)
  end
end
