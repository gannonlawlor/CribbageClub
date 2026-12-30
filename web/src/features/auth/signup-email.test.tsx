import { screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { renderWithRouter } from '@/test/render'
import { http } from '@/api/http-client'
import { LoginPage } from './LoginPage'
import { UpgradePage } from './UpgradePage'

const auth = { token: 't', userId: 'u1', username: 'ann', isGuest: false }

const forms = [
  { name: 'register', page: <LoginPage />, url: '/login?mode=register', path: '/api/auth/register', submit: 'Register' },
  { name: 'upgrade', page: <UpgradePage />, url: '/upgrade', path: '/api/auth/upgrade', submit: 'Upgrade Account' },
]

let post: ReturnType<typeof vi.spyOn>

beforeEach(() => {
  localStorage.clear()
  post = vi.spyOn(http, 'post').mockResolvedValue(auth)
})

afterEach(() => vi.restoreAllMocks())

describe.each(forms)('$name email', ({ page, url, path, submit }) => {
  async function fill(email: string) {
    const user = userEvent.setup()
    renderWithRouter(page, { routerProps: { initialEntries: [url] } })
    await user.type(screen.getByPlaceholderText('Username'), 'ann')
    await user.type(screen.getByPlaceholderText('Password'), 'password123')
    if (email) await user.type(screen.getByPlaceholderText('Email'), email)
    await user.click(screen.getByRole('button', { name: submit }))
  }

  it('is sent to the server', async () => {
    await fill('ann@example.com')
    await waitFor(() =>
      expect(post).toHaveBeenCalledWith(path, {
        username: 'ann',
        password: 'password123',
        email: 'ann@example.com',
      }),
    )
  })

  it.each(['', 'not-an-email', 'ann@localhost'])('blocks "%s"', async (email) => {
    await fill(email)
    expect(post).not.toHaveBeenCalled()
  })
})

it('sign-in does not ask for an email', () => {
  renderWithRouter(<LoginPage />)
  expect(screen.queryByPlaceholderText('Email')).not.toBeInTheDocument()
})
