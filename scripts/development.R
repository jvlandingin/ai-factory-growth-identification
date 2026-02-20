market_mapping$result$representative_companies

market_mapping$result |>
  select(segment_name, representative_companies) |>
  mutate(
    count = map_dbl(
      .x = representative_companies,
      .f = n_distinct
    )
  )

library(tidyr)
market_mapping$result |>
  select(segment_name, representative_companies) |>
  unnest_longer(col = representative_companies) |>
  unnest_wider(col = representative_companies)

market_mapping$result |>
  select(segment_name, estimated_cagr, cagr_derivation)

market_mapping$result$market_research

market_mapping$result |>
  unnest_wider(col = market_research)
