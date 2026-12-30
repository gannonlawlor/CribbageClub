import { render, screen } from '@testing-library/react'
import { Rank, Suit, type GameHistoryEvent } from '@/models'
import { ScorePopupOverlay } from './ScorePopup'

const cutJack: GameHistoryEvent = {
  type: 'DeckCut',
  timestamp: '',
  cutCard: { rank: Rank.JACK, suit: Suit.CLUBS },
  cuttingPlayerId: 'cutter',
  dealerScoredNobs: true,
}

for (const [playerId, side] of [['dealer', 'right-4'], ['cutter', 'left-4']]) {
  it(`shows His Heels on the dealer's side to the ${playerId}`, () => {
    const { rerender } = render(<ScorePopupOverlay history={[]} playerId={playerId} />)
    rerender(<ScorePopupOverlay history={[cutJack]} playerId={playerId} />)
    expect(screen.getByText('his heels').parentElement).toHaveClass(side)
  })
}
