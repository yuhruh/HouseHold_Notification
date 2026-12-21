module PaymentMethods
  # When payment methods became each member's own (AddOwnerToPaymentMethods), every method with no owner
  # went to the member of its household who used it most: their spending first, then the bills they
  # logged, then the fill-ups they added; one nobody used went to the household's owner. Each is marked
  # auto_assigned, so its owner is told once and can give it to someone else (Edit › Belongs To)
  class AssignOwners
    def self.call
      uses = [
        "SELECT payment_method_id, user_id, 3 AS rank FROM spendings",
        "SELECT payment_method_id, created_by_id, 2 FROM records",
        "SELECT payment_method_id, COALESCE(created_by_id, filled_by_id), 1 FROM fill_ups"
      ].join(" UNION ALL ")
      execute <<~SQL
        WITH uses AS (#{uses}),
        counted AS (
          SELECT u.payment_method_id, u.user_id, MAX(u.rank) AS rank, COUNT(*) AS times
          FROM uses u
          JOIN payment_methods pm ON pm.id = u.payment_method_id
          JOIN memberships m ON m.user_id = u.user_id AND m.household_id = pm.household_id
          WHERE u.payment_method_id IS NOT NULL AND u.user_id IS NOT NULL AND pm.user_id IS NULL
          GROUP BY u.payment_method_id, u.user_id
        ),
        best AS (
          SELECT DISTINCT ON (payment_method_id) payment_method_id, user_id
          FROM counted ORDER BY payment_method_id, rank DESC, times DESC, user_id
        )
        UPDATE payment_methods pm SET user_id = best.user_id, auto_assigned = TRUE
        FROM best WHERE best.payment_method_id = pm.id
      SQL
      execute <<~SQL
        UPDATE payment_methods pm SET user_id = m.user_id, auto_assigned = TRUE
        FROM memberships m
        WHERE pm.user_id IS NULL AND m.household_id = pm.household_id AND m.role = 'owner'
      SQL
    end

    def self.execute(sql) = ActiveRecord::Base.connection.execute(sql)
  end
end
