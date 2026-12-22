# Who was seen, per member, household and day. Grain: db/analytics/fct_member_snapshot.sql
class Analytics::FctMemberSnapshot < ApplicationRecord
  self.table_name = "fct_member_snapshot"
end
